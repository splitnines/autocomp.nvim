local M = {}
local installed, displaced = {}, {}
local directions = { next = 1, previous = -1 }
local menu = { next = '<Down>', previous = '<Up>', cancel = '<C-e>', cancel_or_end = '<C-e>' }

-- Query global maps only, even when setup runs in a buffer with local overrides.
local function lookup(code)
  for _, map in ipairs(vim.api.nvim_get_keymap('i')) do
    if map.lhsraw == code or map.lhsrawalt == code then return map end
  end
end

local function native_tab(map)
  return map and (map.desc or ''):match('^vim%.snippet%.jump if active, otherwise ')
end

local function expand(sequence)
  if sequence:lower() == '<nop>' then return '' end
  return vim.keycode(sequence)
end

local function original(map, key)
  if not map or native_tab(map) then return vim.keycode(key) end
  if map.callback then
    local result = map.callback() or ''
    if map.replace_keycodes == 1 then return vim.keycode(result) end
    return result
  end
  return expand(map.rhs)
end

local function handler(action, key, map, cfg)
  return function()
    if vim.bo.buftype == 'prompt' then return original(map, key) end
    local visible = vim.fn.pumvisible() == 1
    if action == 'trigger' then
      if not require('autocomp.lsp').available() then return '' end
      return vim.keycode((visible and '<C-e>' or '') .. '<Cmd>lua vim.lsp.completion.get()<CR>')
    elseif action == 'path' then
      return vim.keycode((visible and '<C-e>' or '') .. '<C-x><C-f>')
    elseif visible then
      if action == 'confirm' then
        local first = vim.fn.complete_info({ 'selected' }).selected == -1
        return vim.keycode(first and '<C-n><C-y>' or '<C-y>')
      end
      return vim.keycode(menu[action])
    end
    local dir = directions[action]
    if dir and cfg.snippets and vim.snippet.active({ direction = dir }) then
      -- Jump outside the expression mapping's textlock.
      return vim.keycode(('<Cmd>lua vim.snippet.jump(%d)<CR>'):format(dir))
    end
    local fallback = cfg.fallback[action]
    if fallback then
      if type(fallback) == 'function' then fallback = fallback() end
      return expand(fallback)
    end
    if action == 'cancel_or_end' then return vim.keycode('<C-o>$') end
    return original(map, key)
  end
end

function M.install(cfg)
  for action, key in pairs(cfg.keys) do
    if key then
      local code = vim.keycode(key)
      local map = lookup(code)
      local consumed = cfg.fallback[action] or action == 'trigger' or action == 'path'
        or action == 'cancel_or_end'
      local safe = not map or native_tab(map) or (map.noremap == 1 and map.script == 0
        and ((map.callback and map.expr == 1) or (map.rhs and map.expr == 0)))
      if not consumed and not safe then
        vim.notify(('autocomp: cannot chain %s; set fallback.%s or keys.%s=false')
          :format(key, action, action), vim.log.levels.WARN)
      elseif not displaced[code] then
        local callback = handler(action, key, safe and map or nil, cfg)
        vim.keymap.set('i', key, callback, {
          expr = true, replace_keycodes = false, silent = true, desc = 'autocomp: ' .. action,
        })
        installed[code] = { key = key, callback = callback, old = map }
      end
    end
  end
end

function M.remove()
  for code, entry in pairs(installed) do
    local current = lookup(code)
    if current and current.callback == entry.callback then
      vim.keymap.del('i', entry.key)
      if entry.old then vim.fn.mapset('i', false, entry.old) end
    else
      displaced[code] = true
    end
  end
  installed = {}
end

return M

local validate = require('autocomp.config')
local keys = require('autocomp.keys')
local lsp = require('autocomp.lsp')
local api = vim.api
local M = {}
local config, group
local saved = {}

local family = { c = true, cpp = true, objc = true, objcpp = true, cuda = true }
local function fix_include(ev)
  if vim.v.event.reason ~= 'accept' or not family[vim.bo[ev.buf].filetype] then return end
  local word = vim.v.completed_item.word
  if not word or word == '' then return end
  local row, col = unpack(api.nvim_win_get_cursor(0))
  local line = api.nvim_get_current_line()
  local left = line:sub(1, col)
  local close = word:sub(-1)
  if line:sub(col + 1, col + 1) ~= close or left:sub(-#word) ~= word then return end
  local header = left:match('^%s*#%s*include%s*(.*)$')
  if not header then return end
  if (close == '>' and header:match('^<[^>]+>$')) or (close == '"' and header:match('^"[^"]+"$')) then
    vim.cmd('silent! undojoin')
    api.nvim_buf_set_text(ev.buf, row - 1, col, row - 1, col + 1, {})
  end
end

-- Let Neovim validate option values. Roll back a failed pair of writes
-- before touching any of the previous setup's hooks or mappings.
local function options(opts)
  local before, after = {}, {}
  local ok, err = pcall(function()
    for _, name in ipairs({ 'completeopt', 'pumborder' }) do
      local old = saved[name]
      local current = vim.go[name]
      before[name] = current
      local original = current
      if old and current == old.applied then original = old.original end
      if opts and opts[name] then
        vim.go[name] = opts[name]
        after[name] = { original = original, applied = vim.go[name] }
      elseif current ~= original then
        vim.go[name] = original
      end
    end
  end)
  if not ok then
    for name, value in pairs(before) do vim.go[name] = value end
    error(err)
  end
  saved = after
end

local function apply(cfg)
  options(cfg.enabled and cfg.completion)
  if group then
    api.nvim_del_augroup_by_id(group)
    group = nil
    keys.remove()
    lsp.stop()
  end
  config = cfg
  if not cfg.enabled then return end
  group = api.nvim_create_augroup('autocomp', { clear = true })
  keys.install(cfg)
  lsp.start(group, cfg.completion)
  if cfg.fix_include_delimiters then
    api.nvim_create_autocmd('CompleteDone', { group = group, callback = fix_include })
  end
end

function M.setup(opts)
  apply(validate(opts))
end

function M.disable()
  if group then apply(vim.tbl_extend('force', config, { enabled = false })) end
end

function M.enable()
  if not group then apply(vim.tbl_extend('force', config or validate(), { enabled = true })) end
end

return M

local M = {}
local api = vim.api
local owned = {}

-- 0.13 has no per-client is_enabled(). Do not take over a buffer already
-- managed by another native completion owner. An omnifunc-only CompleteDone
-- hook is not an enablement.
local function managed(buf)
  for _, ac in ipairs(api.nvim_get_autocmds({ event = 'LspDetach', buffer = buf })) do
    if ac.group_name == 'nvim.lsp.completion_' .. buf then return true end
  end
  return false
end

local function attach(buf, id, opts)
  if not api.nvim_buf_is_loaded(buf) or vim.bo[buf].buftype == 'prompt' then return end
  if owned[buf] and owned[buf][id] then return end
  local client = vim.lsp.get_client_by_id(id)
  local provider = client and (client.server_capabilities or {}).completionProvider
  if type(provider) ~= 'table' or not client:supports_method('textDocument/completion', buf) then
    return
  end
  if not owned[buf] and managed(buf) then return end

  -- enable() snapshots the triggers synchronously. Restore the exact server
  -- list even on failure; no shared mutations survive the registration.
  local original = provider.triggerCharacters
  local triggers = vim.list_extend({}, original or {})
  if opts.autotrigger then
    for _, ch in ipairs(vim.fn.split(opts.extra_trigger_characters, '\\zs')) do
      if not vim.list_contains(triggers, ch) then table.insert(triggers, ch) end
    end
  end
  provider.triggerCharacters = triggers
  local ok, err = pcall(vim.lsp.completion.enable, true, id, buf, { autotrigger = opts.autotrigger })
  provider.triggerCharacters = original
  if not ok then
    vim.notify('autocomp: ' .. tostring(err), vim.log.levels.WARN)
    return
  end
  owned[buf] = owned[buf] or {}
  owned[buf][id] = true
end

function M.available()
  local buf = api.nvim_get_current_buf()
  return owned[buf] ~= nil or managed(buf)
end

function M.start(group, opts)
  api.nvim_create_autocmd('LspAttach', { group = group, callback = function(ev)
    attach(ev.buf, ev.data.client_id, opts)
  end })
  -- Native completion itself unregisters on detach and unload.
  api.nvim_create_autocmd('LspDetach', { group = group, callback = function(ev)
    local clients = owned[ev.buf]
    if clients then
      clients[ev.data.client_id] = nil
      if not next(clients) then owned[ev.buf] = nil end
    end
  end })
  api.nvim_create_autocmd({ 'BufUnload', 'BufWipeout' }, { group = group, callback = function(ev)
    owned[ev.buf] = nil
  end })
  for _, client in ipairs(vim.lsp.get_clients()) do
    for buf in pairs(client.attached_buffers) do attach(buf, client.id, opts) end
  end
end

function M.stop()
  for buf, clients in pairs(owned) do
    if api.nvim_buf_is_valid(buf) then
      for id in pairs(clients) do vim.lsp.completion.enable(false, id, buf) end
    end
  end
  owned = {}
end

return M

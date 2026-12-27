-- In-process RPC transport for real vim.lsp clients. Replies, attachment,
-- conversion of completion items and snippet expansion all run in Neovim.
local M = { requests = {} }

function M.start(name, provider)
  M.requests[name] = {}
  return vim.lsp.start({
    name = name,
    root_dir = vim.fn.getcwd(),
    cmd = function(dispatch)
      local closed, seq = false, 0
      local function exit()
        if not closed then
          closed = true
          vim.schedule(function() dispatch.on_exit(0, 0) end)
        end
      end
      return {
        is_closing = function() return closed end,
        terminate = exit,
        notify = function(method)
          if method == 'exit' then exit() end
          return true
        end,
        request = function(method, params, callback, done)
          seq = seq + 1
          local id, result = seq, nil
          if method == 'initialize' then
            result = { capabilities = { completionProvider = provider } }
          elseif method == 'textDocument/completion' then
            table.insert(M.requests[name], params.context.triggerCharacter or 'manual')
            result = { {
              label = 'printf', kind = 15, insertTextFormat = 2,
              insertText = 'printf($1, $2)$0', documentation = 'fixture docs',
            } }
          end
          vim.schedule(function()
            if done then done(id) end
            callback(nil, result)
          end)
          return true, id
        end,
      }
    end,
  }, { reuse_client = function() return false end })
end

return M

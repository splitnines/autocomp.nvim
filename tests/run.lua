-- Drive a real editor from outside its input loop. No sleeps inside mappings,
-- synthetic menu state, plugin manager, or language server executable needed.
local child = vim.fn.jobstart({ vim.v.progpath, '--clean', '--headless', '--embed', '-n' }, { rpc = true })
local function lua(code, ...)
  return vim.rpcrequest(child, 'nvim_exec_lua', code, { ... })
end
local function eq(expected, actual, label)
  assert(vim.deep_equal(expected, actual), ('%s: expected %s, got %s'):format(
    label or 'check', vim.inspect(expected), vim.inspect(actual)))
end
local function wait(expr, ms)
  assert(vim.wait(ms or 2000, function() return lua('return ' .. expr) end, 10), 'timeout: ' .. expr)
end
local function input(keys)
  vim.rpcrequest(child, 'nvim_input', keys)
  vim.wait(15)
end
local function line() return lua('return vim.api.nvim_get_current_line()') end
local function reset(text, pos)
  input('<Esc><Esc>')
  lua([[local text, pos = ...
    vim.api.nvim_buf_set_lines(0, 0, -1, false, {text})
    vim.api.nvim_win_set_cursor(0, {1, pos or #text})]], text or '', pos)
  input(pos and pos < #text and 'i' or 'A')
end
local function menu(items, start)
  lua('local items, start = ...; vim.fn.complete(start, items)', items or { 'alpha', 'beta', 'gamma' }, start or 1)
  wait('vim.fn.pumvisible() == 1')
end
local function test(name, fn)
  io.write(name .. ' ... ')
  fn()
  eq('', lua('return vim.v.errmsg'), name)
  print('ok')
end

local function run()
  test('clean startup and editing', function()
    lua([[
      vim.opt.rtp:prepend(vim.fn.getcwd())
      old = vim.go.completeopt
      ac = require('autocomp')
      assert(vim.go.completeopt == old and vim.fn.maparg('<CR>', 'i') == '')
      vim.keymap.set('n', '<Tab>', 'gt')
      vim.keymap.set('i', '<C-j>', 'OLD')
      ac.setup()
      assert(vim.go.completeopt == 'menuone,noselect,popup,fuzzy' and vim.go.pumborder == 'rounded')
      vim.bo.autoindent = true
    ]])
    input('i  one<C-Space><CR>two')
    eq({ '  one', '  two' }, lua('return vim.api.nvim_buf_get_lines(0,0,-1,false)'))
    reset('hello', 1)
    input('<C-e>!')
    eq('hello!', line())
  end)

  test('native menu, cycling, confirmation and cancellation', function()
    for _, case in ipairs({ { '', -1, 'alpha' }, { '<Tab>', 0, 'alpha' },
        { '<Tab><Tab>', 1, 'beta' }, { '<S-Tab>', 2, 'gamma' } }) do
      reset()
      menu()
      if case[1] ~= '' then input(case[1]) end
      eq('', line())
      eq(case[2], lua('return vim.fn.complete_info().selected'))
      input('<CR>')
      eq(case[3], line())
    end
    for _, key in ipairs({ '<Esc>', '<C-e>' }) do
      reset('a')
      menu()
      input('<Tab>')
      eq('a', line())
      input(key)
      eq('a', line())
      eq('i', lua('return vim.fn.mode()'))
      input('<Esc>')
      eq('n', lua('return vim.fn.mode()'))
    end
  end)

  test('filename completion with no clients', function()
    for _, switch in ipairs({false, true}) do
      reset('./SPEC')
      if switch then
        menu({'./SPECTRE'})
        input('<Tab>')
      end
      input('<C-f>')
      wait('vim.fn.pumvisible() == 1')
      input('<CR>')
      eq('./SPECIFICATION.md', line())
    end
  end)

  test('configuration, fallback and ownership', function()
    input('<Esc>')
    lua([[
      opts = { keys = { next = '<C-j>', previous = '<C-k>', cancel_or_end = false },
        fallback = { confirm = function() return '<lt>CR>' end }, completion = {completeopt={'menuone','noselect'}} }
      ac.setup(opts); ac.setup(opts)
      assert(opts.keys.confirm == nil and vim.go.completeopt == 'menuone,noselect')
      assert(vim.fn.maparg('<C-e>', 'i') == '' and vim.fn.maparg('<Tab>', 'n') == 'gt')
      local ok, err = pcall(ac.setup, {keys={confirm='<C-i>'}})
      assert(not ok and err:find('next') and err:find('confirm'))
      for _, bad in ipairs({{keys={typo=false}}, {keys={next=''}}, {snippets=1},
        {keys={next=string.rep('x',51)}}, {completion={pumborder='invalid'}},
        {fallback={path='x'}}, {completion={completeopt={'invalid'}}}}) do
        assert(not pcall(ac.setup, bad))
      end
      assert(vim.go.completeopt == 'menuone,noselect')
      assert(#vim.api.nvim_get_autocmds({group='autocomp',event='LspAttach'}) == 1)
    ]])
    reset()
    input('<C-j><CR>')
    eq('OLD<CR>', line())
    reset()
    menu()
    input('<C-k><CR>')
    eq('gamma', line())
    input('<Esc>')
    lua([[
      ac.setup({keys=false})
      assert(vim.fn.maparg('<C-j>', 'i') == 'OLD' and vim.fn.maparg('<CR>', 'i') == '')
      vim.keymap.set('i','<CR>','LOCAL',{buffer=true})
      ac.setup(); ac.disable(); ac.enable()
      assert(vim.fn.maparg('<CR>','i') == 'LOCAL')
      vim.keymap.del('i','<CR>',{buffer=true})
      vim.go.pumborder = 'double'
      ac.setup({enabled=false})
      assert(vim.go.completeopt == old and vim.go.pumborder == 'double')
      ac.setup({completion={pumborder=false,completeopt=false}})
      assert(vim.go.completeopt == old and vim.go.pumborder == 'double')
      ac.setup()
    ]])
  end)

  test('prompt pass-through and ordinary snippet stops without LSP', function()
    lua([[
      home = vim.api.nvim_get_current_buf()
      local prompt = vim.api.nvim_create_buf(false,true)
      vim.bo[prompt].buftype='prompt'
      vim.api.nvim_set_current_buf(prompt)
      ac.setup({fallback={confirm='WRONG'}})
      assert(vim.fn.maparg('<CR>', 'i', false, true).callback() == '\r')
      vim.api.nvim_set_current_buf(home)
      vim.api.nvim_buf_delete(prompt, {force=true})
      ac.setup()
    ]])
    reset()
    lua([[vim.snippet.expand('a$1-b$2-c$0')]])
    input('<Tab>')
    eq(3, lua('return vim.api.nvim_win_get_cursor(0)[2]'))
    input('<S-Tab>')
    eq(1, lua('return vim.api.nvim_win_get_cursor(0)[2]'))
    lua([[ac.setup({snippets=false, fallback={next='SKIP'}})]])
    input('<Tab>')
    eq('aSKIP-b-c', line())
    lua('vim.snippet.stop(); ac.setup()')
  end)

  test('include overlap, cursor and negative cases', function()
    lua("vim.bo.filetype='cpp'")
    for _, case in ipairs({
      { '#include <', 'std', '>', 'stdio.h>', '' },
      { '#include <', 'std', '', 'stdio.h>', '' },
      { '#include "', 'dat', '"', 'datetime.h"', '' },
      { '#include <', 'std', '> // note', 'stdio.h>', ' // note' },
      { '  #  include <é/', 'st', '>', 'stdio.h>', '' },
      { 'vec<vec<', 'i', '>', 'int>', '>' },
      { 'x ', '', '>', '>', '>' },
      { 'f(g(', '', ')', ')', ')' },
      { '"', 'a', '"b"', 'abc"', '"b"' },
      { '#include <', 'std', '>', 'stdio.h>', '>', '<Esc>' },
    }) do
      local before, typed, right, item, rest, cancel = unpack(case)
      reset(before .. typed .. right, #before + #typed)
      menu({item}, #before + 1)
      input(cancel or '<CR>')
      input('X')
      eq(before .. (cancel and typed or item) .. 'X' .. rest, line())
    end
    reset('#include <st>', 12)
    menu({'stdio.h>'}, 11)
    input('<CR><Esc>u')
    eq('#include <st>', line(), 'undo completion and fix together')
    lua("vim.bo.filetype='text'")
    reset('#include <st>', 12)
    menu({'stdio.h>'}, 11)
    input('<CR>X')
    eq('#include <stdio.h>X>', line())
    lua("vim.bo.filetype='cpp'; ac.setup({fix_include_delimiters=false})")
    reset('#include <st>', 12)
    menu({'stdio.h>'}, 11)
    input('<CR>X')
    eq('#include <stdio.h>X>', line())
    lua('ac.setup()')
  end)

  test('pre-attached, late, unsupported and shared clients', function()
    input('<Esc>')
    lua([[
      ac.disable()
      vim.cmd('enew!')
      first = vim.api.nvim_get_current_buf()
      server = dofile('tests/server.lua')
      req = server.requests
      one = server.start('one', {triggerCharacters={'.','/','p'}})
      function attached(id, buf)
        local client = vim.lsp.get_client_by_id(id)
        return client and client.initialized and client.attached_buffers[buf or first]
      end
    ]])
    wait('attached(one)')
    lua([[
      ac.setup(); ac.setup()
      missing = server.start('missing')
      two = server.start('two', {})
      vim.api.nvim_exec_autocmds('LspAttach', {buffer=first,data={client_id=99999}})
      second = vim.api.nvim_create_buf(true, false)
      assert(vim.lsp.buf_attach_client(second, one))
    ]])
    wait('attached(missing) and attached(two) and attached(one, second)')
    eq({'.','/','p'}, lua('return vim.lsp.get_client_by_id(one).server_capabilities.completionProvider.triggerCharacters'))
    reset()
    input('.')
    wait('#req.one == 1')
    eq({'.'}, lua('return req.one'))
    eq(0, lua('return #req.two'))
    reset()
    input('p')
    wait('vim.fn.pumvisible() == 1 and #req.two == 1')
    eq({'.','p'}, lua('return req.one'))
    eq(0, lua('return #req.missing'))
    input('<Esc><Esc>')
    lua('vim.api.nvim_set_current_buf(second)')
    reset()
    input('_')
    wait('#req.one == 3')
    eq(1, lua('return #req.two'))
    input('<Esc><Esc>')
    lua('vim.api.nvim_buf_delete(second, {force=true}); vim.api.nvim_set_current_buf(first)')
    lua('vim.lsp.buf_detach_client(first, two)')
    wait('not attached(two)')
    reset()
    input('9')
    wait('#req.one == 4')
    eq(1, lua('return #req.two'))
  end)

  test('server-only triggers, manual refresh, LSP snippet and remapped jumps', function()
    lua([[ac.setup({completion={extra_trigger_characters=''}})]])
    reset()
    input('a')
    vim.wait(100)
    eq(4, lua('return #req.one'))
    input('/')
    wait('#req.one == 5')
    input('<Esc><Esc>')
    lua([[ac.setup({keys={next='<C-j>', previous='<C-k>'},completion={autotrigger=false}})]])
    reset()
    input('pri')
    vim.wait(100)
    eq(5, lua('return #req.one'))
    input('<C-Space>')
    wait('vim.fn.pumvisible() == 1')
    input('<C-Space>')
    wait('#req.one == 7 and vim.fn.pumvisible() == 1')
    input('<CR>')
    wait('vim.snippet.active()')
    eq('printf(, )', line())
    input('x<C-j>')
    eq(10, lua('return vim.api.nvim_win_get_cursor(0)[2]'))
    input('y<C-k>')
    eq('printf(x, y)', line())
    eq(true, lua('return vim.api.nvim_win_get_cursor(0)[2] <= 8'))
    input('<Esc><Esc>')
    lua('vim.snippet.stop(); vim.lsp.get_client_by_id(one):stop(true)')
    wait('not attached(one)')
    lua("ac.setup(); restart=server.start('restart',{})")
    wait('attached(restart)')
    reset()
    input('p')
    wait('#req.restart == 1 and vim.fn.pumvisible()==1')
    input('<Esc><Esc>')
    lua('ac.disable()')
    reset()
    input('p')
    vim.wait(100)
    eq(1, lua('return #req.restart'))
  end)

  test('foreign native registration and subsequent key owner survive', function()
    lua([[
      vim.lsp.completion.enable(true,restart,first,{autotrigger=true})
      ac.setup()
      vim.keymap.set('i','<CR>','LATER')
      ac.setup(); ac.disable()
      assert(vim.fn.maparg('<CR>', 'i') == 'LATER')
      assert(#vim.api.nvim_get_autocmds({event='InsertCharPre',group='nvim.lsp.completion_'..first}) == 1)
    ]])
  end)
end

local ok, err = xpcall(run, debug.traceback)
if not ok then print(lua('return vim.fn.execute("messages")')) end
vim.fn.jobstop(child)
if not ok then error(err) end

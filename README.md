# autocomp.nvim

Native completion for **Neovim 0.13+**. Type an identifier, use **Tab** or **Shift-Tab** to highlight a result without changing your text, then press **Enter** to accept it. Enter with no selection accepts the first result.

Autocomp configures Neovim’s popup, LSP completion and snippet jumps. It has no runtime dependencies and doesn't install, configure or start language servers. Filename completion and native snippet navigation also work without a server.

## Install

Choose one installation method. If you’re replacing nvim-cmp, read the [migration checklist](#migrating-from-nvim-cmp) first.

### LazyVim

Create `lua/plugins/autocomp.lua` in your Neovim configuration directory:

```lua
return {
  { 'saghen/blink.cmp', enabled = false },
  { 'hrsh7th/nvim-cmp', enabled = false },
  { 'splitnines/autocomp.nvim', lazy = false, opts = {} },
}
```

This replaces LazyVim’s completion engine, not its LSP configuration. `lazy = false` loads autocomp at startup so it can claim Enter before `mini.pairs` loads. Pair insertion still works, but Enter uses autocomp’s normal newline fallback outside the menu.

Remove any explicitly enabled `coding.blink` or `coding.nvim-cmp` extra and check custom specs for direct dependencies on those engines. Restart Neovim, run `:Lazy install` if needed, then restart again. Check `:verbose imap <CR>` if Enter doesn’t accept a suggestion.

### lazy.nvim without LazyVim

Add just the autocomp spec to your plugin list and disable any competing completion engine:

```lua
{ 'splitnines/autocomp.nvim', lazy = false, opts = {} },
```

For both setups, `opts` is passed to `require('autocomp').setup()` automatically. Put your [overrides](#configure) there instead of calling `setup()` a second time.

### Native packages

With Neovim’s built-in package manager, put this in `init.lua`:

```lua
vim.pack.add({ 'https://github.com/splitnines/autocomp.nvim' })
require('autocomp').setup()
```

Or clone into a native start package (default Unix data directory):

```sh
git clone https://github.com/splitnines/autocomp.nvim.git \
  "${XDG_DATA_HOME:-$HOME/.local/share}/nvim/site/pack/local/start/autocomp.nvim"
```

Then add only `require('autocomp').setup()` to `init.lua`. Restart and run `:help autocomp` for the full reference. Loading the module alone does nothing.

## Insert-mode keys

| Key | Action | Menu open | Menu closed |
| --- | --- | --- | --- |
| Tab | `next` | Highlight next | Next snippet stop or Tab |
| Shift-Tab | `previous` | Highlight previous | Previous snippet stop or Shift-Tab |
| Enter | `confirm` | Accept selection or first item | Newline with normal indentation |
| Esc | `cancel` | Restore prefix, stay in Insert | Leave Insert |
| Ctrl-E | `cancel_or_end` | Restore prefix, stay in Insert | End of line (`<C-o>$`) |
| Ctrl-Space | `trigger` | Refresh LSP results | Request LSP completion if available |
| Ctrl-F | `path` | Switch to files | Native filename completion (`<C-x><C-f>`) |

Try typing `./` and pressing Ctrl-F. Esc closes the menu; a second Esc leaves Insert mode. Buffer-local bindings take priority. Prompt buffers pass keys through, and Normal, Select, Terminal and command-line mappings are untouched.

## Configure

Override only what you need. For example, to change the confirmation key while keeping snippet jumps on the navigation keys:

```lua
require('autocomp').setup({
  keys = {
    next = '<C-j>', previous = '<C-k>', confirm = '<Tab>',
    cancel_or_end = false,
  },
  fallback = { next = '<Down>', previous = '<Up>' },
  completion = { extra_trigger_characters = '' }, -- server triggers only
})
```

Each setup starts from defaults. Lists replace entire lists. `keys = false` removes all plugin mappings; `keys = { confirm = false }` leaves just Enter alone. Equivalent keys such as `<Tab>` and `<C-i>` conflict. Use `require('autocomp').disable()` and `.enable()` to toggle the current configuration.

- By default, automatic requests use server triggers plus ASCII letters, digits and `_`. Set `completion = { autotrigger = false }` for manual requests only.
- The defaults are `completeopt=menuone,noselect,popup,fuzzy` and `pumborder=rounded`. Set either field under `completion` to `false` to manage it yourself. Colors come from your colorscheme; documentation comes from the server.
- `snippets = false` disables plugin jump handling, not native LSP snippet expansion. `fix_include_delimiters = false` disables the C-family `#include` correction that removes a duplicated `>` or `"` immediately after acceptance.
- `fallback` accepts a nonrecursive sequence or a function returning one, for example `fallback = { confirm = function() return '<CR>' end }`. Return key notation, not pre-expanded bytes. See `:help autocomp-config` for all defaults.

**Give Enter one owner.** Check `:verbose imap <CR>`. For nvim-autopairs, set `map_cr = false` in its setup, or disable autocomp’s `confirm` binding. No pairing plugin is required. Autocomp can chain ordinary nonrecursive mappings and Lua expression callbacks. If it warns that a mapping cannot safely be chained, supply an explicit fallback or disable that key. A mapping installed after setup wins, including on disable.

## Migrating from nvim-cmp

1. Save `init.lua` and the lockfile. Keep existing plugin checkouts until testing is complete.
2. In one change, remove the `plugin_cmp` dependency from `plugin_lsp`, the cmp spec and sources, and `cfg('*', { capabilities = require('cmp_nvim_lsp').default_capabilities() })`. Preserve unrelated capabilities, Mason, server settings, diagnostics and formatters. Check for independent `cmp-nvim-lsp` registrations: its `InsertEnter` callback can fail without cmp.
3. Remove old completion mappings, `LspAttach` trigger expansion, native completion enablement and the `CompleteDone` delimiter hook. Resolve competing Enter bindings. Install autocomp and call `setup()` once. No extra `vim.lsp.enable('lua_ls')` is needed.
4. Fully restart Neovim. Sourcing `init.lua` does not unload cmp. Verify the first Insert entry, LSP suggestions and Ctrl-F before cleaning unused plugins. Never test both engines at once.
5. **Rollback:** disable or remove autocomp, restore the saved cmp spec, sources, capabilities, mappings and lockfile together, then restart.

## Scope and testing

This is not full cmp parity. Paths are manual. There are no bundled snippets, bracket pairing, custom ranking or extra completion sources. Neovim controls filtering, timing and snippet expansion. Neovim 0.13 has no public per-client completion ownership query, so autocomp leaves an already-managed native completion buffer to its existing owner. Avoid mixing native completion managers in the same buffer.

Run from the repository root with no network, external server or test framework:

```sh
nvim --clean --headless -l tests/run.lua
```

The suite drives a clean child Neovim with real Insert-mode input, native candidates, and in-process mock LSP clients. Tested on Neovim 0.13.0. Terminal smoke checks with Clangd 23.1.7 and LuaLS 3.19.4 covered automatic suggestions, rounded popups, documentation and acceptance; Clangd also passed the duplicate `#include` closer check.

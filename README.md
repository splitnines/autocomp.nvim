# autocomp.nvim

Native completion for **Neovim 0.13+**. Type an identifier, use **Tab** or **Shift-Tab** to highlight a result without changing your text, then press **Enter** to accept it. Enter with no selection accepts the first result.

Autocomp configures Neovim’s popup, LSP completion and snippet jumps. It has no runtime dependencies and doesn't install, configure or start language servers. Filename completion and native snippet navigation also work without a server.

## Install

### lazy.nvim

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

## Scope and testing

Run from the repository root with no network, external server or test framework:

```sh
nvim --clean --headless -l tests/run.lua
```

The suite drives a clean child Neovim with real Insert-mode input, native candidates, and in-process mock LSP clients. Tested on Neovim 0.13.0. Terminal smoke checks with Clangd 23.1.7 and LuaLS 3.19.4 covered automatic suggestions, rounded popups, documentation and acceptance; Clangd also passed the duplicate `#include` closer check.

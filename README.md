# abc.nvim

A minimal Neovim plugin that prints "Hello, world!" on startup.

## Installation

[lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "<your-github-user>/abc.nvim",
  build = ":AbcInstall",
  opts = { message = "Hello, world!" }, -- optional
}
```

The `build` step runs `:AbcInstall`, which clones
[abc-tools](https://github.com/donuk/abc-tools) into
`stdpath("data")/abc.nvim/abc-tools` (or `git pull`s it if already there).
Requires `git` and `python3`. Run `:AbcInstall` again at any time to update.

[packer.nvim](https://github.com/wbthomason/packer.nvim):

```lua
use {
  "<your-github-user>/abc.nvim",
  run = ":AbcInstall",
}
```

## Transposing

```vim
:[range]AbcTranspose {amount} [diatonic] [flats]
```

The range defaults to the whole buffer. `{amount}` may be negative.

- `:AbcTranspose 2` transposes up two semitones, changing the `K:` line.
- `:AbcTranspose -3 flats` goes down three semitones, preferring flat keys.
- `:'<,'>AbcTranspose 2 diatonic` moves notes up two scale steps and leaves the key alone.

Transposing a range that doesn't include its `K:` line treats the music as
being in C, so include the header when transposing part of a tune.

Counts can't be negative in normal mode, so there are up and down mappings.
None are bound by default; the count is the amount (default 1). In normal mode
they act on the whole buffer, in visual mode on the selection:

```lua
vim.keymap.set({ "n", "x" }, "<leader>tu", "<Plug>(AbcTransposeUp)")
vim.keymap.set({ "n", "x" }, "<leader>td", "<Plug>(AbcTransposeDown)")
```

`<Plug>(AbcTransposeDiatonicUp)` and `<Plug>(AbcTransposeDiatonicDown)` do the
same diatonically.

## Configuration

```lua
require("abc").setup({
  message = "Hello, world!",
  python = "python3",
  abc_tools_repo = "https://github.com/donuk/abc-tools.git",
  abc_tools_dir = vim.fn.stdpath("data") .. "/abc.nvim/abc-tools",
})
```

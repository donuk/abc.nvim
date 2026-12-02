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

## Configuration

```lua
require("abc").setup({
  message = "Hello, world!",
  python = "python3",
  abc_tools_repo = "https://github.com/donuk/abc-tools.git",
  abc_tools_dir = vim.fn.stdpath("data") .. "/abc.nvim/abc-tools",
})
```

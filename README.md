# hello.nvim

A minimal Neovim plugin that prints "Hello, world!" on startup.

## Installation

[lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "<your-github-user>/hello.nvim",
  build = ":HelloInstall",
  opts = { message = "Hello, world!" }, -- optional
}
```

The `build` step runs `:HelloInstall`, which clones
[abc-tools](https://github.com/donuk/abc-tools) into
`stdpath("data")/hello.nvim/abc-tools` (or `git pull`s it if already there).
Requires `git` and `python3`. Run `:HelloInstall` again at any time to update.

[packer.nvim](https://github.com/wbthomason/packer.nvim):

```lua
use {
  "<your-github-user>/hello.nvim",
  run = ":HelloInstall",
}
```

## Configuration

```lua
require("hello").setup({
  message = "Hello, world!",
  python = "python3",
  abc_tools_repo = "https://github.com/donuk/abc-tools.git",
  abc_tools_dir = vim.fn.stdpath("data") .. "/hello.nvim/abc-tools",
})
```

# hello.nvim

A minimal Neovim plugin that prints "Hello, world!" on startup.

## Installation

[lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "<your-github-user>/hello.nvim",
  opts = { message = "Hello, world!" }, -- optional
}
```

[packer.nvim](https://github.com/wbthomason/packer.nvim):

```lua
use "<your-github-user>/hello.nvim"
```

## Configuration

```lua
require("hello").setup({ message = "Hello, world!" })
```

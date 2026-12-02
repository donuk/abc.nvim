if vim.g.loaded_hello then
  return
end
vim.g.loaded_hello = true

vim.api.nvim_create_autocmd("VimEnter", {
  group = vim.api.nvim_create_augroup("hello", { clear = true }),
  callback = function()
    require("hello").hello()
  end,
})

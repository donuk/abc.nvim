if vim.g.loaded_abc then
  return
end
vim.g.loaded_abc = true

vim.api.nvim_create_user_command("AbcInstall", function()
  require("abc.tools").install()
end, { desc = "Clone or update abc-tools" })

vim.api.nvim_create_autocmd("VimEnter", {
  group = vim.api.nvim_create_augroup("abc", { clear = true }),
  callback = function()
    require("abc").hello()
  end,
})

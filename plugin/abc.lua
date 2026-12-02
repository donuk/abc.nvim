if vim.g.loaded_abc then
  return
end
vim.g.loaded_abc = true

vim.api.nvim_create_user_command("AbcInstall", function()
  require("abc.tools").install()
end, { desc = "Clone or update abc-tools" })

vim.api.nvim_create_user_command("AbcTranspose", function(cmd)
  require("abc.tools").command(cmd)
end, {
  nargs = "+",
  range = "%",
  complete = function()
    return { "diatonic", "flats" }
  end,
  desc = "Transpose ABC notation: {amount} [diatonic] [flats]",
})

vim.keymap.set("n", "<Plug>(AbcTransposeUp)", function()
  require("abc.tools").transpose_lines(1, vim.fn.line("$"), vim.v.count1)
end, { desc = "Transpose buffer up by [count]" })
vim.keymap.set("n", "<Plug>(AbcTransposeDown)", function()
  require("abc.tools").transpose_lines(1, vim.fn.line("$"), -vim.v.count1)
end, { desc = "Transpose buffer down by [count]" })
vim.keymap.set("x", "<Plug>(AbcTransposeUp)", function()
  require("abc.tools").transpose_selection(vim.v.count1)
end, { desc = "Transpose selection up by [count]" })
vim.keymap.set("x", "<Plug>(AbcTransposeDown)", function()
  require("abc.tools").transpose_selection(-vim.v.count1)
end, { desc = "Transpose selection down by [count]" })

vim.api.nvim_create_autocmd("VimEnter", {
  group = vim.api.nvim_create_augroup("abc", { clear = true }),
  callback = function()
    require("abc").hello()
  end,
})

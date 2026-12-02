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

vim.api.nvim_create_user_command("AbcRekey", function(cmd)
  require("abc.tools").rekey_command(cmd)
end, {
  nargs = 1,
  range = "%",
  desc = "Change the key signature, keeping the sounding pitches: {key}",
})

vim.api.nvim_create_user_command("AbcRebar", function(cmd)
  require("abc.tools").rebar_command(cmd)
end, {
  nargs = 1,
  range = "%",
  desc = "Redraw barlines every {beats} beats",
})

local transpose_plugs = {
  { "AbcTransposeUp", 1, {} },
  { "AbcTransposeDown", -1, {} },
  { "AbcTransposeDiatonicUp", 1, { diatonic = true } },
  { "AbcTransposeDiatonicDown", -1, { diatonic = true } },
}
for _, plug in ipairs(transpose_plugs) do
  local name, sign, opts = unpack(plug)
  vim.keymap.set("n", "<Plug>(" .. name .. ")", function()
    require("abc.tools").transpose_lines(1, vim.fn.line("$"), sign * vim.v.count1, opts)
  end, { desc = name .. " buffer by [count]" })
  vim.keymap.set("x", "<Plug>(" .. name .. ")", function()
    require("abc.tools").transpose_selection(sign * vim.v.count1, opts)
  end, { desc = name .. " selection by [count]" })
end

vim.api.nvim_create_autocmd("VimEnter", {
  group = vim.api.nvim_create_augroup("abc", { clear = true }),
  callback = function()
    require("abc").hello()
  end,
})

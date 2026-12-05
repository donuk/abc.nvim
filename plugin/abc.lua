if vim.g.loaded_abc then
  return
end
vim.g.loaded_abc = true

vim.api.nvim_create_user_command("AbcInstall", function()
  require("abc.tools").install()
end, { desc = "Clone or update abc-tools" })

local format_words = {
  "bars=",
  "beam=",
  "nobeam",
  "align=none",
  "align=bars",
  "align=beat-group",
  "align-scope=consecutive",
  "align-scope=global",
}

local function complete_words(words)
  return function(arglead)
    return vim.tbl_filter(function(word)
      return vim.startswith(word, arglead)
    end, words)
  end
end

vim.api.nvim_create_user_command("AbcTranspose", function(cmd)
  require("abc.tools").command(cmd)
end, {
  nargs = "+",
  range = "%",
  bang = true,
  complete = complete_words(vim.list_extend({ "diatonic", "flats" }, format_words)),
  desc = "Transpose ABC notation: {amount} [diatonic] [flats] [bars=N] [beam=M:P] [nobeam]",
})

vim.api.nvim_create_user_command("AbcTransform", function(cmd)
  require("abc.tools").transform_command(cmd)
end, {
  nargs = "+",
  range = "%",
  bang = true,
  complete = function()
    return { "transpose", "rekey", "rebar", "--load", "--bars-per-line", "--beam", "--no-beam" }
  end,
  desc = "Run abc_transform.py operations on the range: {operation ...}",
})

vim.api.nvim_create_user_command("AbcPlay", function(cmd)
  require("abc.tools").play_command(cmd)
end, {
  nargs = "*",
  range = "%",
  bang = true,
  desc = "Play the range as audio; arguments are passed to abc2wav.py",
})

vim.api.nvim_create_user_command("AbcPlayWav", function(cmd)
  require("abc.player").play_wav(cmd.fargs[1])
end, { nargs = 1, complete = "file", desc = "Play a wav file with the first player found" })

vim.api.nvim_create_user_command("AbcStop", function()
  require("abc.player").stop()
end, { desc = "Stop the running wav player" })

vim.api.nvim_create_user_command("AbcRekey", function(cmd)
  require("abc.tools").rekey_command(cmd)
end, {
  nargs = "+",
  range = "%",
  bang = true,
  complete = complete_words(format_words),
  desc = "Change the key signature, keeping the sounding pitches: {key} [bars=N] [beam=M:P] [nobeam]",
})

vim.api.nvim_create_user_command("AbcRebar", function(cmd)
  require("abc.tools").rebar_command(cmd)
end, {
  nargs = "+",
  range = "%",
  bang = true,
  complete = complete_words(format_words),
  desc = "Redraw barlines every {beats} beats: {beats} [bars=N] [beam=M:P] [nobeam]",
})

vim.api.nvim_create_user_command("AbcFormat", function(cmd)
  require("abc.tools").format_command(cmd)
end, {
  nargs = "*",
  range = "%",
  bang = true,
  complete = complete_words(format_words),
  desc = "Reformat bars per line and beaming: [bars=N] [beam=M:P] [nobeam]",
})

vim.api.nvim_create_user_command("AbcFormatInfo", function()
  require("abc.tools").format_info()
end, { desc = "Show the format settings in effect for this buffer and where they come from" })

vim.api.nvim_create_autocmd("FileType", {
  pattern = "abc",
  callback = function(args)
    require("abc.fold").attach(args.buf)
  end,
})

vim.api.nvim_create_user_command("AbcFold", function(cmd)
  require("abc.fold").command(cmd)
end, {
  nargs = 1,
  range = "%",
  bang = true,
  complete = function(arglead)
    return require("abc.fold").complete(arglead)
  end,
  desc = "Close all folds of a voice or part (! to open): voice=ID or part=ID",
})

vim.keymap.set("n", "<Plug>(AbcFormat)", function()
  local bars = vim.v.count > 0 and vim.v.count or nil
  require("abc.tools").format_lines(1, vim.fn.line("$"), nil, { bars = bars })
end, { desc = "AbcFormat buffer, [count] bars per line" })
vim.keymap.set("x", "<Plug>(AbcFormat)", function()
  local bars = vim.v.count > 0 and vim.v.count or nil
  require("abc.tools").format_selection({ bars = bars })
end, { desc = "AbcFormat selection, [count] bars per line" })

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

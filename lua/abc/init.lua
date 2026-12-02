local M = {}

M.config = {
  python = "python3",
  wav_player = ":AbcPlayWav",
  include_headers = true,
  abc_tools_repo = "https://github.com/donuk/abc-tools.git",
  abc_tools_dir = vim.fn.stdpath("data") .. "/abc.nvim/abc-tools",
}

function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", M.config, opts or {})
end

-- Set up mappings under `prefix`, e.g. setup_mappings("<leader>a") gives
-- <leader>au, <leader>ad, <leader>ar and so on. Transpose maps accept a count
-- in normal mode and act on the selection in visual mode; rekey and rebar
-- prompt on the command line, so they take the range there too.
function M.setup_mappings(prefix)
  prefix = prefix or "<leader>a"
  local mappings = {
    { { "n", "x" }, "u", "<Plug>(AbcTransposeUp)", "transpose up [count]" },
    { { "n", "x" }, "d", "<Plug>(AbcTransposeDown)", "transpose down [count]" },
    { { "n", "x" }, "U", "<Plug>(AbcTransposeDiatonicUp)", "transpose up diatonically [count]" },
    { { "n", "x" }, "D", "<Plug>(AbcTransposeDiatonicDown)", "transpose down diatonically [count]" },
    { { "n", "x" }, "r", ":AbcRekey ", "rekey to {key}" },
    { { "n", "x" }, "b", ":AbcRebar ", "rebar every {beats} beats" },
    { { "n", "x" }, "p", ":AbcPlay<CR>", "play" },
    { { "n" }, "s", ":AbcStop<CR>", "stop playing" },
  }
  for _, mapping in ipairs(mappings) do
    local modes, lhs, rhs, desc = unpack(mapping)
    vim.keymap.set(modes, prefix .. lhs, rhs, { desc = "ABC: " .. desc })
  end
end

return M

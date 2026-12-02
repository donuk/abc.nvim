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

return M

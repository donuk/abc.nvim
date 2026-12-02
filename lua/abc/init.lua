local M = {}

M.config = {
  message = "Hello, world!",
  python = "python3",
  wav_player = ":AbcPlayWav",
  abc_tools_repo = "https://github.com/donuk/abc-tools.git",
  abc_tools_dir = vim.fn.stdpath("data") .. "/abc.nvim/abc-tools",
}

function M.hello()
  vim.notify(M.config.message, vim.log.levels.INFO)
end

function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", M.config, opts or {})
end

return M

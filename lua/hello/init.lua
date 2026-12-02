local M = {}

M.config = {
  message = "Hello, world!",
}

function M.hello()
  vim.notify(M.config.message, vim.log.levels.INFO)
end

function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", M.config, opts or {})
end

return M

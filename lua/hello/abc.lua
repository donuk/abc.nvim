local M = {}

local function config()
  return require("hello").config
end

local function script_path()
  return config().abc_tools_dir .. "/abc_transpose.py"
end

function M.installed()
  return vim.uv.fs_stat(script_path()) ~= nil
end

function M.install()
  local cfg = config()
  local cmd
  if vim.uv.fs_stat(cfg.abc_tools_dir .. "/.git") then
    cmd = { "git", "-C", cfg.abc_tools_dir, "pull", "--ff-only" }
  else
    vim.fn.mkdir(vim.fn.fnamemodify(cfg.abc_tools_dir, ":h"), "p")
    cmd = { "git", "clone", "--depth", "1", cfg.abc_tools_repo, cfg.abc_tools_dir }
  end

  local res = vim.system(cmd, { text = true }):wait()
  if res.code ~= 0 then
    vim.notify("abc-tools install failed:\n" .. (res.stderr or ""), vim.log.levels.ERROR)
    return false
  end
  vim.notify("abc-tools installed in " .. cfg.abc_tools_dir, vim.log.levels.INFO)
  return true
end

function M.transpose(amount, input, opts, on_done)
  if not M.installed() then
    return vim.notify("abc-tools is not installed; run :HelloInstall", vim.log.levels.ERROR)
  end
  opts = opts or {}
  local cmd = { config().python, script_path(), tostring(amount) }
  if opts.diatonic then
    table.insert(cmd, "--diatonic")
  end
  if opts.flats then
    table.insert(cmd, "--flats")
  end
  vim.system(cmd, { text = true, stdin = input }, vim.schedule_wrap(function(res)
    if res.code ~= 0 then
      return vim.notify("abc_transpose failed:\n" .. (res.stderr or ""), vim.log.levels.ERROR)
    end
    on_done(res.stdout)
  end))
end

return M

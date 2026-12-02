local M = {}

local function config()
  return require("abc").config
end

function M.installed()
  return vim.uv.fs_stat(config().abc_tools_dir .. "/abc_transform.py") ~= nil
end

function M.install()
  local cfg = config()
  local steps
  if vim.uv.fs_stat(cfg.abc_tools_dir .. "/.git") then
    -- fetch and reset rather than pull, so a force-pushed upstream still updates
    local git = { "git", "-C", cfg.abc_tools_dir }
    steps = {
      vim.list_extend(vim.list_slice(git), { "fetch", "--depth", "1", "origin", "HEAD" }),
      vim.list_extend(vim.list_slice(git), { "reset", "--hard", "FETCH_HEAD" }),
    }
  else
    vim.fn.mkdir(vim.fn.fnamemodify(cfg.abc_tools_dir, ":h"), "p")
    steps = { { "git", "clone", "--depth", "1", cfg.abc_tools_repo, cfg.abc_tools_dir } }
  end

  for _, cmd in ipairs(steps) do
    local res = vim.system(cmd, { text = true }):wait()
    if res.code ~= 0 then
      vim.notify("abc-tools install failed:\n" .. (res.stderr or ""), vim.log.levels.ERROR)
      return false
    end
  end
  vim.notify("abc-tools installed in " .. cfg.abc_tools_dir, vim.log.levels.INFO)
  return true
end

-- The scripts print their usage text after the error, so pick out the error line.
local function error_summary(script, stderr)
  local lines = vim.tbl_filter(function(line)
    return line ~= ""
  end, vim.split(stderr or "", "\n", { plain = true }))
  for _, line in ipairs(lines) do
    if line:match("^abc[%w_]*%.py:") then
      return line
    end
  end
  return lines[#lines] or script .. " failed"
end

local function run(script, args, input, on_done)
  if not M.installed() then
    return vim.notify("abc-tools is not installed or out of date; run :AbcInstall", vim.log.levels.ERROR)
  end
  local cmd = { config().python, config().abc_tools_dir .. "/" .. script }
  vim.list_extend(cmd, args)
  vim.system(cmd, { text = true, stdin = input }, vim.schedule_wrap(function(res)
    if res.code ~= 0 then
      return vim.notify(error_summary(script, res.stderr), vim.log.levels.ERROR)
    end
    on_done(res.stdout)
  end))
end

function M.transform(args, input, on_done)
  run("abc_transform.py", args, input, on_done)
end

local function transpose_args(amount, opts)
  local args = { "transpose", tostring(amount) }
  if opts and opts.diatonic then
    table.insert(args, "--diatonic")
  end
  if opts and opts.flats then
    table.insert(args, "--flats")
  end
  return args
end

function M.transform_lines(line1, line2, args)
  local buf = vim.api.nvim_get_current_buf()
  local tick = vim.api.nvim_buf_get_changedtick(buf)
  local lines = vim.api.nvim_buf_get_lines(buf, line1 - 1, line2, false)
  M.transform(args, table.concat(lines, "\n") .. "\n", function(out)
    if not vim.api.nvim_buf_is_valid(buf) or vim.api.nvim_buf_get_changedtick(buf) ~= tick then
      return vim.notify("abc: buffer changed during transform; not applied", vim.log.levels.WARN)
    end
    local result = vim.split(out, "\n", { plain = true })
    if result[#result] == "" then
      table.remove(result)
    end
    vim.api.nvim_buf_set_lines(buf, line1 - 1, line2, false, result)
  end)
end

function M.transpose_lines(line1, line2, amount, opts)
  M.transform_lines(line1, line2, transpose_args(amount, opts))
end

function M.rekey_lines(line1, line2, key)
  M.transform_lines(line1, line2, { "rekey", key })
end

function M.rebar_lines(line1, line2, beats)
  M.transform_lines(line1, line2, { "rebar", tostring(beats) })
end

function M.play_lines(line1, line2, args)
  local player = require("abc.player")
  local lines = vim.api.nvim_buf_get_lines(0, line1 - 1, line2, false)
  local wav = player.wav_path()
  local cmd = { "-o", wav }
  vim.list_extend(cmd, args)
  player.stop()
  run("abc2wav.py", cmd, table.concat(lines, "\n") .. "\n", function()
    player.play(wav)
  end)
end

function M.transform_command(cmd)
  local args = vim.list_slice(cmd.fargs)
  for i, arg in ipairs(args) do
    if (arg == "--load" or arg == "load") and args[i + 1] then
      args[i + 1] = vim.fn.expand(args[i + 1])
    end
  end
  M.transform_lines(cmd.line1, cmd.line2, args)
end

function M.command(cmd)
  local amount = tonumber(cmd.fargs[1])
  if not amount or amount ~= math.floor(amount) then
    return vim.notify("AbcTranspose: first argument must be an integer", vim.log.levels.ERROR)
  end
  local opts = {}
  for i = 2, #cmd.fargs do
    local flag = cmd.fargs[i]
    if flag ~= "diatonic" and flag ~= "flats" then
      return vim.notify("AbcTranspose: unknown argument '" .. flag .. "'", vim.log.levels.ERROR)
    end
    opts[flag] = true
  end
  M.transpose_lines(cmd.line1, cmd.line2, amount, opts)
end

function M.rekey_command(cmd)
  M.rekey_lines(cmd.line1, cmd.line2, cmd.args)
end

function M.rebar_command(cmd)
  local beats = tonumber(cmd.args)
  if not beats or beats <= 0 or beats ~= math.floor(beats) then
    return vim.notify("AbcRebar: argument must be a positive integer", vim.log.levels.ERROR)
  end
  M.rebar_lines(cmd.line1, cmd.line2, beats)
end

function M.transpose_selection(amount, opts)
  local first, last = vim.fn.line("v"), vim.fn.line(".")
  if first > last then
    first, last = last, first
  end
  vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
  M.transpose_lines(first, last, amount, opts)
end

return M

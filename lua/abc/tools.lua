local M = {}

local function config()
  return require("abc").config
end

local function script_path()
  return config().abc_tools_dir .. "/abc_transpose.py"
end

function M.installed()
  return vim.uv.fs_stat(script_path()) ~= nil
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

local function run(script, args, input, on_done)
  if not M.installed() then
    return vim.notify("abc-tools is not installed; run :AbcInstall", vim.log.levels.ERROR)
  end
  local cmd = { config().python, config().abc_tools_dir .. "/" .. script }
  vim.list_extend(cmd, args)
  vim.system(cmd, { text = true, stdin = input }, vim.schedule_wrap(function(res)
    if res.code ~= 0 then
      -- the scripts print their usage text after the error; keep only the error
      local first_line = vim.split(res.stderr or "", "\n", { plain = true })[1]
      return vim.notify(script .. " failed: " .. first_line, vim.log.levels.ERROR)
    end
    on_done(res.stdout)
  end))
end

function M.transpose(amount, input, opts, on_done)
  opts = opts or {}
  local args = { tostring(amount) }
  if opts.diatonic then
    table.insert(args, "--diatonic")
  end
  if opts.flats then
    table.insert(args, "--flats")
  end
  run("abc_transpose.py", args, input, on_done)
end

local function apply_lines(line1, line2, runner)
  local buf = vim.api.nvim_get_current_buf()
  local tick = vim.api.nvim_buf_get_changedtick(buf)
  local lines = vim.api.nvim_buf_get_lines(buf, line1 - 1, line2, false)
  runner(table.concat(lines, "\n") .. "\n", function(out)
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
  apply_lines(line1, line2, function(input, on_done)
    M.transpose(amount, input, opts, on_done)
  end)
end

function M.rekey_lines(line1, line2, key)
  apply_lines(line1, line2, function(input, on_done)
    run("abc_transform.py", { "rekey", key }, input, on_done)
  end)
end

function M.rebar_lines(line1, line2, beats)
  apply_lines(line1, line2, function(input, on_done)
    run("abc_transform.py", { "rebar", tostring(beats) }, input, on_done)
  end)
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

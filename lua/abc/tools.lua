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

-- Marks where the real range starts in the input when header context is prepended.
local MARKER = "%abc.nvim-range-start"

-- Info fields that make up a tune's header, as opposed to lyrics and symbol lines.
local function is_header_field(line)
  local name = line:match("^(%a):")
  return name ~= nil and name ~= "w" and name ~= "W" and name ~= "s"
end

-- The info fields (X:, M:, L:, K:, ...) from the start of the tune containing
-- `line1` up to the line before it, so a range starting mid-tune still knows
-- its meter, default note length and key.
local function header_context(buf, line1, range)
  if line1 <= 1 then
    return {}
  end
  for _, line in ipairs(range) do
    if line:match("%S") then
      if line:match("^X:") then
        return {}
      end
      break
    end
  end
  local before = vim.api.nvim_buf_get_lines(buf, 0, line1 - 1, false)
  local start = 1
  for i = #before, 1, -1 do
    if before[i]:match("^X:") then
      start = i
      break
    end
  end
  local context = {}
  for i = start, #before do
    if is_header_field(before[i]) then
      table.insert(context, before[i])
    end
  end
  return context
end

local function use_headers(headers)
  if headers == nil then
    return config().include_headers
  end
  return headers
end

-- Returns the text to send for the range, and whether header context was added.
local function range_input(buf, line1, line2, headers)
  local lines = vim.api.nvim_buf_get_lines(buf, line1 - 1, line2, false)
  local context = use_headers(headers) and header_context(buf, line1, lines) or {}
  if #context == 0 then
    return table.concat(lines, "\n") .. "\n", false
  end
  local input = vim.list_extend(context, { MARKER })
  vim.list_extend(input, lines)
  return table.concat(input, "\n") .. "\n", true
end

function M.transform_lines(line1, line2, args, headers)
  local buf = vim.api.nvim_get_current_buf()
  local tick = vim.api.nvim_buf_get_changedtick(buf)
  local input, has_context = range_input(buf, line1, line2, headers)
  M.transform(args, input, function(out)
    if not vim.api.nvim_buf_is_valid(buf) or vim.api.nvim_buf_get_changedtick(buf) ~= tick then
      return vim.notify("abc: buffer changed during transform; not applied", vim.log.levels.WARN)
    end
    local result = vim.split(out, "\n", { plain = true })
    if result[#result] == "" then
      table.remove(result)
    end
    if has_context then
      local marker
      for i, line in ipairs(result) do
        if line == MARKER then
          marker = i
          break
        end
      end
      if not marker then
        return vim.notify("abc: could not find the range in the output; not applied", vim.log.levels.ERROR)
      end
      result = vim.list_slice(result, marker + 1)
    end
    vim.api.nvim_buf_set_lines(buf, line1 - 1, line2, false, result)
  end)
end

function M.transpose_lines(line1, line2, amount, opts)
  M.transform_lines(line1, line2, transpose_args(amount, opts), opts and opts.headers)
end

function M.rekey_lines(line1, line2, key, headers)
  M.transform_lines(line1, line2, { "rekey", key }, headers)
end

function M.rebar_lines(line1, line2, beats, headers)
  M.transform_lines(line1, line2, { "rebar", tostring(beats) }, headers)
end

function M.play_lines(line1, line2, args, headers)
  local player = require("abc.player")
  local input = range_input(vim.api.nvim_get_current_buf(), line1, line2, headers)
  local wav = player.wav_path()
  local cmd = { "-o", wav }
  vim.list_extend(cmd, args)
  player.stop()
  run("abc2wav.py", cmd, input, function()
    player.play(wav)
  end)
end

-- `:Command!` does the opposite of the include_headers setting for that run.
local function bang_headers(cmd)
  if cmd.bang then
    return not config().include_headers
  end
end

function M.play_command(cmd)
  M.play_lines(cmd.line1, cmd.line2, cmd.fargs, bang_headers(cmd))
end

function M.transform_command(cmd)
  local args = vim.list_slice(cmd.fargs)
  for i, arg in ipairs(args) do
    if (arg == "--load" or arg == "load") and args[i + 1] then
      args[i + 1] = vim.fn.expand(args[i + 1])
    end
  end
  M.transform_lines(cmd.line1, cmd.line2, args, bang_headers(cmd))
end

function M.command(cmd)
  local amount = tonumber(cmd.fargs[1])
  if not amount or amount ~= math.floor(amount) then
    return vim.notify("AbcTranspose: first argument must be an integer", vim.log.levels.ERROR)
  end
  local opts = { headers = bang_headers(cmd) }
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
  M.rekey_lines(cmd.line1, cmd.line2, cmd.args, bang_headers(cmd))
end

function M.rebar_command(cmd)
  local beats = tonumber(cmd.args)
  if not beats or beats <= 0 or beats ~= math.floor(beats) then
    return vim.notify("AbcRebar: argument must be a positive integer", vim.log.levels.ERROR)
  end
  M.rebar_lines(cmd.line1, cmd.line2, beats, bang_headers(cmd))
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

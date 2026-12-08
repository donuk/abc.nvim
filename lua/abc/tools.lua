local M = {}

local function config()
  return require("abc").config
end

function M.installed()
  for _, script in ipairs({ "abc_transform.py", "abc_format.py" }) do
    if not vim.uv.fs_stat(config().abc_tools_dir .. "/" .. script) then
      return false
    end
  end
  return true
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

function M.transform(args, input, on_done, script)
  run(script or "abc_transform.py", args, input, on_done)
end

local FORMAT_SOURCES = { "config", "b:abc_format", "file", "command" }

local NEST_MODES = {
  ["as-is"] = true,
  ["voices-in-parts"] = true,
  ["parts-in-voices"] = true,
  interleaved = true,
}

local function new_format()
  return { beam = {}, from = { beam = {} } }
end

local function set_bars(fmt, value, errors)
  local bars = tonumber(value)
  if not bars or bars < 1 or bars ~= math.floor(bars) then
    return table.insert(errors, "bars must be a positive integer, got '" .. tostring(value) .. "'")
  end
  fmt.bars = bars
end

local ALIGN_MODES = { "none", "bars", "beat-group" }
local ALIGN_SCOPES = { "consecutive", "global" }

-- `label` is the name the user wrote, which differs from `key` for `align-scope=`.
local function set_choice(fmt, key, label, choices, value, errors)
  if vim.tbl_contains(choices, value) then
    fmt[key] = value
  else
    table.insert(errors, label .. " must be one of " .. table.concat(choices, ", ") .. ", got '" .. tostring(value) .. "'")
  end
end

-- `pattern` is a string like "3,2,2" or "none", or a list of numbers.
local function set_beam(fmt, meter, pattern, errors)
  local numerator = tostring(meter):match("^(%d+)/%d+$")
  if not numerator then
    return table.insert(errors, "beam meter must look like 6/8, got '" .. tostring(meter) .. "'")
  end
  if type(pattern) == "table" then
    pattern = table.concat(pattern, ",")
  end
  pattern = tostring(pattern)
  if pattern ~= "none" then
    local total = 0
    for _, part in ipairs(vim.split(pattern, ",", { plain = true })) do
      if not part:match("^%d+$") or tonumber(part) == 0 then
        return table.insert(errors, "beam pattern for " .. meter .. " must be pulse counts like 3,2,2 or 'none'")
      end
      total = total + tonumber(part)
    end
    if total ~= tonumber(numerator) then
      return table.insert(errors, "beam pattern " .. pattern .. " adds up to " .. total .. ", not " .. numerator)
    end
  end
  fmt.beam[meter] = pattern
end

-- `nest` is one of abc-tools' nesting modes, including "as-is".
local function set_nest(fmt, value, errors)
  value = tostring(value)
  if not NEST_MODES[value] then
    return table.insert(
      errors,
      "nest must be as-is, voices-in-parts, parts-in-voices or interleaved, got '" .. value .. "'"
    )
  end
  fmt.nest = value
end

-- Parses `bars=N`, `beam=METER:PATTERN`, `nest=MODE`, `nobeam`, `align=MODE`
-- and `align-scope=SCOPE` words, as used on commands and in `% abc.nvim:`
-- comments. Returns the format and a list of errors.
local function parse_format_tokens(tokens)
  local fmt, errors = new_format(), {}
  for _, token in ipairs(tokens) do
    local key, value = token:match("^([%w-]+)=(.*)$")
    if token == "nobeam" then
      fmt.auto_beam = false
    elseif key == "bars" then
      set_bars(fmt, value, errors)
    elseif key == "align" then
      set_choice(fmt, "align", "align", ALIGN_MODES, value, errors)
    elseif key == "align-scope" then
      set_choice(fmt, "align_scope", "align-scope", ALIGN_SCOPES, value, errors)
    elseif key == "beam" then
      local meter, pattern = value:match("^([^:]+):(.+)$")
      if meter then
        set_beam(fmt, meter, pattern, errors)
      else
        table.insert(errors, "beam expects METER:PATTERN, e.g. beam=7/8:3,2,2")
      end
    elseif key == "nest" then
      set_nest(fmt, value, errors)
    else
      table.insert(errors, "unknown argument '" .. token .. "'")
    end
  end
  return fmt, errors
end

-- Parses a `{ bars =, beam =, auto_beam =, nest =, align =, align_scope = }`
-- table from setup() or b:abc_format.
local function parse_format_table(raw)
  local fmt, errors = new_format(), {}
  if type(raw) ~= "table" then
    return fmt, errors
  end
  if raw.bars ~= nil then
    set_bars(fmt, raw.bars, errors)
  end
  if raw.auto_beam ~= nil then
    fmt.auto_beam = raw.auto_beam and true or false
  end
  if raw.nest ~= nil then
    set_nest(fmt, raw.nest, errors)
  end
  if raw.align ~= nil then
    set_choice(fmt, "align", "align", ALIGN_MODES, raw.align, errors)
  end
  if raw.align_scope ~= nil then
    set_choice(fmt, "align_scope", "align_scope", ALIGN_SCOPES, raw.align_scope, errors)
  end
  if type(raw.beam) == "table" then
    for meter, pattern in pairs(raw.beam) do
      set_beam(fmt, meter, pattern, errors)
    end
  end
  return fmt, errors
end

-- Layers `source` over `target`; beam entries merge per meter.
local function apply_format(target, source, name)
  if source.bars then
    target.bars, target.from.bars = source.bars, name
  end
  if source.auto_beam ~= nil then
    target.auto_beam, target.from.auto_beam = source.auto_beam, name
  end
  for _, key in ipairs({ "nest", "align", "align_scope" }) do
    if source[key] then
      target[key], target.from[key] = source[key], name
    end
  end
  for meter, pattern in pairs(source.beam or {}) do
    target.beam[meter], target.from.beam[meter] = pattern, name
  end
end

-- Settings from `% abc.nvim: bars=4 beam=7/8:3,2,2` comments anywhere in the buffer.
local function file_format(buf)
  local fmt, errors = new_format(), {}
  for lnum, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    local rest = line:match("^%%%s*abc%.nvim:%s*(.-)%s*$")
    if rest then
      local fold = require("abc.fold")
      local tokens = vim.tbl_filter(function(token)
        return not fold.is_fold_token(token)
      end, vim.split(rest, "%s+", { trimempty = true }))
      local parsed, errs = parse_format_tokens(tokens)
      apply_format(fmt, parsed, "file")
      for _, err in ipairs(errs) do
        table.insert(errors, "line " .. lnum .. ": " .. err)
      end
    end
  end
  return fmt, errors
end

-- Merges, lowest to highest priority: setup() `format`, `b:abc_format`, the
-- file's `% abc.nvim:` comments, then `overrides` (already parsed, from the command).
local function resolve_format(buf, overrides)
  local merged = new_format()
  local layers = {
    { parse_format_table(config().format) },
    { parse_format_table(vim.b[buf].abc_format) },
    { file_format(buf) },
  }
  for i, layer in ipairs(layers) do
    local fmt, errors = unpack(layer)
    apply_format(merged, fmt, FORMAT_SOURCES[i])
    for _, err in ipairs(errors) do
      vim.notify("abc: ignoring " .. FORMAT_SOURCES[i] .. " setting: " .. err, vim.log.levels.WARN)
    end
  end
  if overrides then
    apply_format(merged, overrides, "command")
  end
  return merged
end

local function sorted_meters(fmt)
  local meters = vim.tbl_keys(fmt.beam)
  table.sort(meters)
  return meters
end

local function format_args(fmt)
  local args = {}
  if fmt.bars then
    vim.list_extend(args, { "--bars-per-line", tostring(fmt.bars) })
  end
  if fmt.auto_beam == false then
    table.insert(args, "--no-beam")
  end
  if fmt.nest then
    vim.list_extend(args, { "--nest", fmt.nest })
  end
  if fmt.align then
    vim.list_extend(args, { "--align", fmt.align })
  end
  if fmt.align_scope then
    vim.list_extend(args, { "--align-scope", fmt.align_scope })
  end
  for _, meter in ipairs(sorted_meters(fmt)) do
    vim.list_extend(args, { "--beam", meter .. ":" .. fmt.beam[meter] })
  end
  return args
end

-- Parses format words from a command, notifying and returning nil on a bad one.
local function command_format(name, tokens)
  local fmt, errors = parse_format_tokens(tokens)
  if #errors > 0 then
    vim.notify(name .. ": " .. errors[1], vim.log.levels.ERROR)
    return nil
  end
  return fmt
end

-- Shows the format settings in effect for the current buffer, and where each came from.
function M.format_info()
  local fmt = resolve_format(vim.api.nvim_get_current_buf())
  local lines = {
    "bars per line: " .. (fmt.bars and (fmt.bars .. " (" .. fmt.from.bars .. ")") or "1 (abc-tools default)"),
    "default beaming: "
      .. (fmt.auto_beam == false and "off" or "on")
      .. " ("
      .. (fmt.from.auto_beam or "abc-tools default")
      .. ")",
    "part/voice nesting: "
      .. (fmt.nest and (fmt.nest .. " (" .. fmt.from.nest .. ")") or "as-is (abc-tools default)"),
    "alignment: " .. (fmt.align or "none") .. " (" .. (fmt.from.align or "abc-tools default") .. ")",
    "alignment scope: " .. (fmt.align_scope or "consecutive") .. " (" .. (fmt.from.align_scope or "abc-tools default") .. ")",
  }
  for _, meter in ipairs(sorted_meters(fmt)) do
    table.insert(lines, "beam " .. meter .. ": " .. fmt.beam[meter] .. " (" .. fmt.from.beam[meter] .. ")")
  end
  vim.notify(table.concat(lines, "\n"), vim.log.levels.INFO)
end

-- Returns "key" if a K: field comes before any note data on the line,
-- "notes" if note data comes first, or nil if neither.
local function key_before_notes_on_line(line)
  local i = 1
  while i <= #line do
    local char = line:sub(i, i)
    if char == "%" then
      return nil
    elseif char == '"' then
      local close = line:find('"', i + 1, true)
      i = close and close + 1 or #line + 1
    elseif char == "!" or char == "+" then
      local close = line:find(char, i + 1, true)
      i = close and close + 1 or #line + 1
    elseif char == "[" then
      local token = line:sub(i):match("^%[[A-Za-z]:[^%]]*%]")
      if token then
        if token:match("^%[K:") then
          return "key"
        end
        i = i + #token
      else
        local close = line:find("]", i + 1, true) or #line + 1
        local body = line:sub(i + 1, close - 1)
        if body:match("^%s*[%^_=]*[A-Ga-g]") then
          return "notes"
        end
        i = close + 1
      end
    elseif char == "{" then
      local close = line:find("}", i + 1, true) or #line + 1
      if line:sub(i + 1, close - 1):match("[A-Ga-gzxZ]") then
        return "notes"
      end
      i = close + 1
    elseif char:match("[A-Ga-gzxZ]") then
      return "notes"
    else
      i = i + 1
    end
  end
  return nil
end

-- True when the range has a key signature before its first note data, so
-- transposing should change the key too. Otherwise keep the key and write
-- accidentals relative to it.
local function has_key_before_notes(buf, line1, line2)
  local lines = vim.api.nvim_buf_get_lines(buf, line1 - 1, line2, false)
  for _, line in ipairs(lines) do
    local field = line:match("^([A-Za-z]):")
    if field then
      if field == "K" then
        return true
      end
    elseif not line:match("^%s*%%") then
      local found = key_before_notes_on_line(line)
      if found == "key" then
        return true
      elseif found == "notes" then
        return false
      end
    end
  end
  return false
end

local function transpose_args(amount, opts, keep_key)
  local args = { "transpose", tostring(amount) }
  if opts and opts.diatonic then
    table.insert(args, "--diatonic")
  end
  if opts and opts.flats then
    table.insert(args, "--flats")
  end
  if keep_key then
    table.insert(args, "--keep-key")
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

-- `fmt` holds format overrides from the command; `script` defaults to abc_transform.py.
function M.transform_lines(line1, line2, args, headers, fmt, script)
  local buf = vim.api.nvim_get_current_buf()
  local tick = vim.api.nvim_buf_get_changedtick(buf)
  local input, has_context = range_input(buf, line1, line2, headers)
  -- Format flags go first so any typed on the command (AbcTransform) win.
  local full_args = vim.list_extend(format_args(resolve_format(buf, fmt)), args)
  M.transform(full_args, input, function(out)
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
  end, script)
end

function M.transpose_lines(line1, line2, amount, opts)
  local keep_key = not has_key_before_notes(vim.api.nvim_get_current_buf(), line1, line2)
  M.transform_lines(line1, line2, transpose_args(amount, opts, keep_key), opts and opts.headers, opts and opts.format)
end

function M.rekey_lines(line1, line2, key, headers, fmt)
  M.transform_lines(line1, line2, { "rekey", key }, headers, fmt)
end

function M.rebar_lines(line1, line2, beats, headers, fmt)
  M.transform_lines(line1, line2, { "rebar", tostring(beats) }, headers, fmt)
end

-- Reformat only (bars per line and beaming), leaving the music unchanged.
function M.format_lines(line1, line2, headers, fmt)
  M.transform_lines(line1, line2, {}, headers, fmt, "abc_format.py")
end

local NOTE_ORDERS = { highest = true, lowest = true }
local INSTRUMENT_MODES = { concert = true, written = true }

local function voices_args(operation, note_order)
  local args = { operation }
  if note_order then
    vim.list_extend(args, { "--note-order", note_order })
  end
  return args
end

function M.collapse_voices_lines(line1, line2, note_order, headers, fmt)
  M.transform_lines(line1, line2, voices_args("collapse-voices", note_order), headers, fmt)
end

function M.expand_voices_lines(line1, line2, note_order, headers, fmt)
  M.transform_lines(line1, line2, voices_args("expand-voices", note_order), headers, fmt)
end

function M.instrument_transpose_lines(line1, line2, mode, amount, headers, fmt)
  local args = { "instrument-transpose", mode }
  if amount then
    vim.list_extend(args, { "--amount", tostring(amount) })
  end
  M.transform_lines(line1, line2, args, headers, fmt)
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
  local format_tokens = {}
  for i = 2, #cmd.fargs do
    local arg = cmd.fargs[i]
    if arg == "diatonic" or arg == "flats" then
      opts[arg] = true
    else
      table.insert(format_tokens, arg)
    end
  end
  opts.format = command_format("AbcTranspose", format_tokens)
  if not opts.format then
    return
  end
  M.transpose_lines(cmd.line1, cmd.line2, amount, opts)
end

function M.rekey_command(cmd)
  local fmt = command_format("AbcRekey", vim.list_slice(cmd.fargs, 2))
  if fmt then
    M.rekey_lines(cmd.line1, cmd.line2, cmd.fargs[1], bang_headers(cmd), fmt)
  end
end

function M.rebar_command(cmd)
  local beats = tonumber(cmd.fargs[1])
  if not beats or beats <= 0 or beats ~= math.floor(beats) then
    return vim.notify("AbcRebar: first argument must be a positive integer", vim.log.levels.ERROR)
  end
  local fmt = command_format("AbcRebar", vim.list_slice(cmd.fargs, 2))
  if fmt then
    M.rebar_lines(cmd.line1, cmd.line2, beats, bang_headers(cmd), fmt)
  end
end

function M.format_command(cmd)
  local fmt = command_format("AbcFormat", cmd.fargs)
  if fmt then
    M.format_lines(cmd.line1, cmd.line2, bang_headers(cmd), fmt)
  end
end

-- Reformat the range and nest parts and voices using one of abc-tools' modes.
function M.nest_command(cmd, mode)
  M.format_lines(cmd.line1, cmd.line2, bang_headers(cmd), { nest = mode })
end

local function selection_range()
  local first, last = vim.fn.line("v"), vim.fn.line(".")
  if first > last then
    first, last = last, first
  end
  vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
  return first, last
end

-- `[highest|lowest] [format words]`
local function voices_command(name, run)
  return function(cmd)
    local rest = vim.list_slice(cmd.fargs)
    local note_order
    if NOTE_ORDERS[rest[1]] then
      note_order = table.remove(rest, 1)
    end
    local fmt = command_format(name, rest)
    if fmt then
      run(cmd.line1, cmd.line2, note_order, bang_headers(cmd), fmt)
    end
  end
end

M.collapse_voices_command = voices_command("AbcCollapseVoices", function(...)
  M.collapse_voices_lines(...)
end)

M.expand_voices_command = voices_command("AbcExpandVoices", function(...)
  M.expand_voices_lines(...)
end)

-- `{concert|written} [amount] [format words]`
function M.instrument_transpose_command(cmd)
  local mode = cmd.fargs[1]
  if not INSTRUMENT_MODES[mode] then
    return vim.notify("AbcInstrumentTranspose: first argument must be 'concert' or 'written'", vim.log.levels.ERROR)
  end
  local rest = vim.list_slice(cmd.fargs, 2)
  local amount
  if rest[1] and not rest[1]:find("=", 1, true) and rest[1] ~= "nobeam" then
    amount = tonumber(table.remove(rest, 1))
    if not amount or amount ~= math.floor(amount) then
      return vim.notify("AbcInstrumentTranspose: amount must be an integer", vim.log.levels.ERROR)
    end
  end
  local fmt = command_format("AbcInstrumentTranspose", rest)
  if fmt then
    M.instrument_transpose_lines(cmd.line1, cmd.line2, mode, amount, bang_headers(cmd), fmt)
  end
end

function M.transpose_selection(amount, opts)
  local first, last = selection_range()
  M.transpose_lines(first, last, amount, opts)
end

function M.format_selection(fmt)
  local first, last = selection_range()
  M.format_lines(first, last, nil, fmt)
end

return M

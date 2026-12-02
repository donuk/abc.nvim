local M = {}

local cache = {}

local NESTINGS = { auto = true, ["parts-first"] = true, ["voices-first"] = true }

local function config()
  return require("abc").config
end

-- Words in a `% abc.nvim:` comment that belong to folding, not formatting.
function M.is_fold_token(token)
  return token == "nofold" or token:match("^fold=") ~= nil
end

-- Merges setup() `fold` with b:abc_fold.
local function base_settings(buf)
  local buffer_opts = vim.b[buf].abc_fold
  return vim.tbl_extend("force", config().fold, type(buffer_opts) == "table" and buffer_opts or {})
end

-- Adds the file's `% abc.nvim: nofold fold=voices-first` comments on top.
local function settings(buf, lines)
  local opts = base_settings(buf)
  for lnum, line in ipairs(lines) do
    local rest = line:match("^%%%s*abc%.nvim:%s*(.-)%s*$")
    if rest then
      for _, token in ipairs(vim.split(rest, "%s+", { trimempty = true })) do
        if token == "nofold" then
          opts.disabled = true
        elseif token:match("^fold=") then
          local value = token:sub(6)
          if NESTINGS[value] then
            opts.nesting = value
          else
            vim.schedule(function()
              vim.notify(
                "abc: ignoring file setting: line " .. lnum .. ": fold must be auto, parts-first or voices-first",
                vim.log.levels.WARN
              )
            end)
          end
        end
      end
    end
  end
  if not NESTINGS[opts.nesting] then
    opts.nesting = "auto"
  end
  return opts
end

local function voice_name(rest)
  return rest:match('%f[%w]name="([^"]*)"') or rest:match('%f[%w]nm="([^"]*)"')
end

-- Returns "part" or "voice", the id, and (for voices) the name, if the line
-- starts a part or voice in a tune body.
local function body_event(line)
  local part = line:match("^P:%s*(.-)%s*$") or line:match("^%[P:%s*([^%]]-)%s*%]")
  if part and part ~= "" then
    return "part", part
  end
  local id, rest = line:match("^V:%s*([^%s%]]+)(.*)$")
  if not id then
    id, rest = line:match("^%[V:%s*([^%s%]]+)([^%]]*)%]")
  end
  if id then
    return "voice", id, voice_name(rest)
  end
end

local function parse_tune(lines, first, last, opts, base, add)
  local header_end = first
  for l = first + 1, last do
    if lines[l]:match("^K:") then
      header_end = l
      break
    end
  end

  local title
  for l = first, header_end do
    title = lines[l]:match("^T:%s*(.-)%s*$")
    if title then
      break
    end
  end

  if opts.tune then
    add({ kind = "tune", first = first, last = last, level = base, id = lines[first]:match("^X:%s*(.-)%s*$"), title = title })
  end
  if opts.header and header_end > first + 1 then
    add({ kind = "header", first = first + 1, last = header_end, level = base + 1 })
  end

  -- Body `V:1` lines usually have no name; it comes from the header's definition.
  local voice_names = {}
  for l = first, header_end do
    local id, rest = lines[l]:match("^V:%s*([^%s%]]+)(.*)$")
    if id then
      voice_names[id] = voice_name(rest)
    end
  end

  local events, present, count, repeated = {}, {}, { part = {}, voice = {} }, {}
  for l = header_end + 1, last do
    local kind, id, name = body_event(lines[l])
    if kind and opts[kind] then
      table.insert(events, { kind = kind, id = id, name = name or (kind == "voice" and voice_names[id] or nil), line = l })
      present[kind] = true
      count[kind][id] = (count[kind][id] or 0) + 1
      if count[kind][id] > 1 then
        repeated[kind] = true
      end
    end
  end

  -- Whichever of parts and voices is outermost gets the lower level. With
  -- "auto", voices are outermost only when the parts repeat under each voice
  -- while the voices themselves don't.
  local outer, inner
  if present.part and present.voice then
    local nesting = opts.nesting
    if nesting == "auto" then
      nesting = (repeated.part and not repeated.voice) and "voices-first" or "parts-first"
    end
    if nesting == "voices-first" then
      outer, inner = "voice", "part"
    else
      outer, inner = "part", "voice"
    end
  else
    outer = present.part and "part" or "voice"
  end

  for k, ev in ipairs(events) do
    local region_end = last
    for j = k + 1, #events do
      if events[j].kind == outer or ev.kind == inner then
        region_end = events[j].line - 1
        break
      end
    end
    add({
      kind = ev.kind,
      id = ev.id,
      name = ev.name,
      first = ev.line,
      last = region_end,
      level = base + (ev.kind == outer and 1 or 2),
    })
  end
end

local function parse(buf)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local opts = settings(buf, lines)
  local state = { regions = {}, depth = {}, starts = {}, info = {} }
  if opts.disabled then
    return state
  end

  local function add(region)
    table.insert(state.regions, region)
  end
  local base = opts.tune and 1 or 0
  local i, n = 1, #lines
  while i <= n do
    if lines[i]:match("^X:") then
      local last = i
      while last < n and lines[last + 1]:match("%S") and not lines[last + 1]:match("^X:") do
        last = last + 1
      end
      parse_tune(lines, i, last, opts, base, add)
      i = last + 1
    else
      i = i + 1
    end
  end

  for _, region in ipairs(state.regions) do
    for l = region.first, region.last do
      state.depth[l] = math.max(state.depth[l] or 0, region.level)
    end
    if (state.starts[region.first] or 0) < region.level then
      state.starts[region.first] = region.level
      state.info[region.first] = region
    end
  end
  return state
end

-- Parsed regions are cached until the buffer changes, since foldexpr asks per line.
local function get(buf)
  local tick = vim.api.nvim_buf_get_changedtick(buf)
  local state = cache[buf]
  if not state or state.tick ~= tick then
    state = parse(buf)
    state.tick = tick
    cache[buf] = state
  end
  return state
end

function M.expr()
  local state = get(vim.api.nvim_get_current_buf())
  local lnum = vim.v.lnum
  local start = state.starts[lnum]
  if start then
    return ">" .. start
  end
  return tostring(state.depth[lnum] or 0)
end

local function label(region)
  if region.kind == "tune" then
    return "X:" .. region.id .. ((region.title and region.title ~= "") and (" " .. region.title) or "")
  elseif region.kind == "part" then
    return "P:" .. region.id
  elseif region.kind == "voice" then
    return "V:" .. region.id .. (region.name and (" " .. region.name) or "")
  end
  return "Header"
end

function M.text()
  local state = get(vim.api.nvim_get_current_buf())
  local region = state.info[vim.v.foldstart]
  if not region then
    return vim.fn.foldtext()
  end
  local count = vim.v.foldend - vim.v.foldstart + 1
  return "+" .. string.rep("-", vim.v.foldlevel) .. " " .. label(region) .. " (" .. count .. " lines)"
end

-- Turns on expression folding in the current window if `fold.enable` is set.
function M.attach(buf)
  if not base_settings(buf).enable then
    return
  end
  vim.opt_local.foldmethod = "expr"
  vim.opt_local.foldexpr = "v:lua.require'abc.fold'.expr()"
  vim.opt_local.foldtext = "v:lua.require'abc.fold'.text()"
  vim.api.nvim_create_autocmd("BufWipeout", {
    buffer = buf,
    once = true,
    callback = function()
      cache[buf] = nil
    end,
  })
end

-- :[range]AbcFold[!] voice=ID | part=ID closes (or with ! opens) every such fold.
function M.command(cmd)
  local kind, id = (cmd.fargs[1] or ""):match("^(%a+)=(.+)$")
  if (kind ~= "voice" and kind ~= "part") or #cmd.fargs > 1 then
    return vim.notify("AbcFold: expected voice=ID or part=ID", vim.log.levels.ERROR)
  end
  if vim.wo.foldmethod ~= "expr" or not vim.wo.foldexpr:find("abc.fold", 1, true) then
    return vim.notify("AbcFold: folding is not enabled in this window (see `fold.enable`)", vim.log.levels.ERROR)
  end
  local found = 0
  for _, region in ipairs(get(vim.api.nvim_get_current_buf()).regions) do
    if region.kind == kind and region.id == id and region.first >= cmd.line1 and region.first <= cmd.line2 then
      found = found + 1
      local closed = vim.fn.foldclosed(region.first)
      if cmd.bang then
        if closed == region.first then
          vim.cmd(region.first .. "foldopen")
        end
      elseif closed == -1 and region.last > region.first then
        -- a one-line fold can't close, and trying would close its parent instead
        vim.cmd(region.first .. "foldclose")
      end
    end
  end
  if found == 0 then
    vim.notify("AbcFold: no " .. kind .. " '" .. id .. "' in range", vim.log.levels.WARN)
  end
end

function M.complete(arglead)
  local seen, words = {}, {}
  for _, region in ipairs(get(vim.api.nvim_get_current_buf()).regions) do
    if region.kind == "voice" or region.kind == "part" then
      local word = region.kind .. "=" .. region.id
      if not seen[word] and vim.startswith(word, arglead) then
        seen[word] = true
        table.insert(words, word)
      end
    end
  end
  table.sort(words)
  return words
end

return M

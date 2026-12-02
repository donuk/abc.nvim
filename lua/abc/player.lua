local M = {}

M.candidates = {
  { "paplay" },
  { "pw-play" },
  { "aplay", "-q" },
  { "afplay" },
  { "ffplay", "-nodisp", "-autoexit", "-loglevel", "quiet" },
  { "mpv", "--no-video", "--really-quiet" },
  { "play", "-q" },
  { "cvlc", "--play-and-exit", "--quiet" },
}

local job
local wav

function M.wav_path()
  wav = wav or (vim.fn.tempname() .. ".wav")
  return wav
end

function M.stop()
  if job then
    job:kill(15)
    job = nil
  end
end

local function spawn(argv)
  M.stop()
  local this
  this = vim.system(argv, { text = true }, vim.schedule_wrap(function(res)
    if job == this then
      job = nil
    end
    if res.code ~= 0 and res.signal == 0 then
      vim.notify(argv[1] .. " failed: " .. vim.trim(res.stderr or ""), vim.log.levels.ERROR)
    end
  end))
  job = this
end

-- The default `wav_player`: play with the first of M.candidates that is installed.
function M.play_wav(file)
  for _, candidate in ipairs(M.candidates) do
    if vim.fn.executable(candidate[1]) == 1 then
      local argv = vim.list_slice(candidate)
      table.insert(argv, file)
      return spawn(argv)
    end
  end
  local names = vim.tbl_map(function(candidate)
    return candidate[1]
  end, M.candidates)
  vim.notify(
    "abc: no wav player found (tried " .. table.concat(names, ", ") .. "); set wav_player in setup()",
    vim.log.levels.ERROR
  )
end

-- Play `file` with the configured `wav_player`: a ":Command" that is given the
-- file, a function called with the file, or an argv list the file is appended to.
function M.play(file)
  local player = require("abc").config.wav_player
  if type(player) == "function" then
    return player(file)
  elseif type(player) == "table" then
    local argv = vim.list_slice(player)
    table.insert(argv, file)
    return spawn(argv)
  elseif type(player) == "string" and player:sub(1, 1) == ":" then
    return vim.cmd(player:sub(2) .. " " .. vim.fn.fnameescape(file))
  elseif type(player) == "string" then
    return spawn({ player, file })
  end
  vim.notify("abc: wav_player must be a string, list or function", vim.log.levels.ERROR)
end

return M

local M = {}

M.config = {
  python = "python3",
  wav_player = ":AbcPlayWav",
  include_headers = true,
  -- Output layout for transforms. `bars` is the number of bars per line,
  -- `beam` maps a meter to its beam grouping, e.g. { ["7/8"] = "3,2,2" } or
  -- { ["4/4"] = "none" }, `nest` rearranges parts and voices, e.g.
  -- "voices-in-parts", `align` pads lines so bars ("bars") or beat groups
  -- ("beat-group") line up, and `align_scope` is "consecutive" (only
  -- neighbouring music lines) or "global" (the whole tune). Unset values use
  -- the abc-tools defaults ("as-is", "none" and "consecutive").
  format = {
    bars = nil,
    beam = {},
    auto_beam = true,
    nest = nil,
    align = nil,
    align_scope = nil,
  },
  -- Folding of tunes, headers, parts and voices. Off unless `enable` is set.
  -- `nesting` is "auto", "parts-first" or "voices-first".
  fold = {
    enable = false,
    tune = true,
    header = false,
    part = true,
    voice = true,
    nesting = "auto",
  },
  abc_tools_repo = "https://github.com/donuk/abc-tools.git",
  abc_tools_dir = vim.fn.stdpath("data") .. "/abc.nvim/abc-tools",
}

function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", M.config, opts or {})
end

local function current_range()
  if vim.fn.mode():match("^[vV\22]") then
    local first, last = vim.fn.line("v"), vim.fn.line(".")
    if first > last then
      first, last = last, first
    end
    vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
    return first, last
  end
  return 1, vim.fn.line("$")
end

local function rebar_range(first, last, beats)
  if not beats or beats <= 0 or beats ~= math.floor(beats) then
    return vim.notify("AbcRebar: argument must be a positive integer", vim.log.levels.ERROR)
  end
  require("abc.tools").rebar_lines(first, last, beats)
end

local function instrument_transpose_range(first, last, amount)
  vim.ui.select({ "concert", "written" }, { prompt = "Instrument transpose to:" }, function(mode)
    if mode then
      require("abc.tools").instrument_transpose_lines(first, last, mode, amount)
    end
  end)
end

-- Set up mappings under `prefix`, e.g. setup_mappings("<leader>a") gives
-- <leader>au, <leader>ad, <leader>ar and so on. Transpose, rebar and
-- instrument-transpose maps accept a count in normal mode and act on the
-- selection in visual mode; rekey prompts on the command line, so it takes
-- the range there too.
function M.setup_mappings(prefix)
  prefix = prefix or "<leader>a"
  local mappings = {
    { { "n", "x" }, "u", "<Plug>(AbcTransposeUp)", "transpose up [count]" },
    { { "n", "x" }, "d", "<Plug>(AbcTransposeDown)", "transpose down [count]" },
    { { "n", "x" }, "U", "<Plug>(AbcTransposeDiatonicUp)", "transpose up diatonically [count]" },
    { { "n", "x" }, "D", "<Plug>(AbcTransposeDiatonicDown)", "transpose down diatonically [count]" },
    { { "n", "x" }, "r", ":AbcRekey ", "rekey to {key}" },
    {
      { "n", "x" },
      "b",
      function()
        local beats = vim.v.count
        local first, last = current_range()
        if beats > 0 then
          return rebar_range(first, last, beats)
        end
        vim.ui.input({ prompt = "Rebar every n beats: " }, function(input)
          rebar_range(first, last, tonumber(input))
        end)
      end,
      "rebar every [count] beats, or prompt for the beats",
    },
    { { "n", "x" }, "c", ":AbcCollapseVoices<CR>", "collapse voices into one" },
    { { "n", "x" }, "e", ":AbcExpandVoices<CR>", "expand chords into voices" },
    {
      { "n", "x" },
      "i",
      function()
        local amount = vim.v.count > 0 and vim.v.count or nil
        local first, last = current_range()
        instrument_transpose_range(first, last, amount)
      end,
      "switch concert/written pitch, [count] semitones",
    },
    { { "n", "x" }, "f", "<Plug>(AbcFormat)", "reformat, [count] bars per line" },
    { { "n", "x" }, "nv", ":AbcNestVoicesInParts<CR>", "nest each voice inside its part" },
    { { "n", "x" }, "np", ":AbcNestPartsInVoices<CR>", "nest each part inside its voice" },
    { { "n", "x" }, "ni", ":AbcNestInterleaved<CR>", "interleave the voices within each part" },
    { { "n", "x" }, "p", ":AbcPlay<CR>", "play" },
    { { "n" }, "s", ":AbcStop<CR>", "stop playing" },
  }
  for _, mapping in ipairs(mappings) do
    local modes, lhs, rhs, desc = unpack(mapping)
    vim.keymap.set(modes, prefix .. lhs, rhs, { desc = "ABC: " .. desc })
  end
end

return M

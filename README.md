# abc.nvim

A Neovim plugin for working with ABC notation: transpose, rekey, rebar and
play tunes, using [abc-tools](https://github.com/donuk/abc-tools).

## Installation

[lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "<your-github-user>/abc.nvim",
  build = ":AbcInstall",
  opts = {}, -- optional, see Configuration
}
```

The `build` step runs `:AbcInstall`, which clones
[abc-tools](https://github.com/donuk/abc-tools) into
`stdpath("data")/abc.nvim/abc-tools` (or `git pull`s it if already there).
Requires `git` and `python3`. Run `:AbcInstall` again at any time to update.

[packer.nvim](https://github.com/wbthomason/packer.nvim):

```lua
use {
  "<your-github-user>/abc.nvim",
  run = ":AbcInstall",
}
```

## Transposing

```vim
:[range]AbcTranspose {amount} [diatonic] [flats] [bars=N] [beam=METER:PATTERN] [nest=MODE] [nobeam]
```

The range defaults to the whole buffer. `{amount}` may be negative.

- `:AbcTranspose 2` transposes up two semitones, changing the `K:` line.
- `:AbcTranspose -3 flats` goes down three semitones, preferring flat keys.
- `:'<,'>AbcTranspose 2 diatonic` moves notes up two scale steps and leaves the key alone.

If the range has a key signature (a `K:` line or inline `[K:...]`) before its
first note, the key is transposed along with the notes. Otherwise the plugin
passes `--keep-key`, so the key signature is left alone and the notes are
written with accidentals relative to it. That means transposing just the music
lines of a tune keeps the `K:` line as it is.

Counts can't be negative in normal mode, so there are up and down mappings.
The count is the amount (default 1). In normal mode they act on the whole
buffer, in visual mode on the selection. `setup_mappings` binds them, along
with the other commands, under a prefix:

```lua
require("abc").setup_mappings("<leader>a")
```

That gives these mappings:

| Key                 | Action                                      |
| ------------------- | ------------------------------------------- |
| `<leader>au` / `ad` | transpose up / down [count]                 |
| `<leader>aU` / `aD` | transpose up / down diatonically [count]    |
| `<leader>ar`        | `:AbcRekey {key}` (also in visual mode)     |
| `<leader>ab`        | rebar every [count] beats, or prompt        |
| `<leader>ac`        | `:AbcCollapseVoices`                        |
| `<leader>ae`        | `:AbcExpandVoices`                          |
| `<leader>ai` / `aI` | `:AbcInstrumentTranspose written` / `concert` (no count) |
| `<leader>af`        | reformat, [count] bars per line             |
| `<leader>anv`       | nest each voice inside its part              |
| `<leader>anp`       | nest each part inside its voice              |
| `<leader>ani`       | interleave the voices within each part       |
| `<leader>ap`        | `:AbcPlay` (range is the selection)         |
| `<leader>as`        | `:AbcStop`                                  |

Nothing is bound until you call `setup_mappings`; put the call in your own
config (e.g. `after/plugin/abc.lua`) with whichever prefix you like. You can
also map the `<Plug>`s yourself. `<Plug>(AbcTransposeUp)` and
`<Plug>(AbcTransposeDown)` do the chromatic transposes,
`<Plug>(AbcTransposeDiatonicUp)` and `<Plug>(AbcTransposeDiatonicDown)` the
diatonic ones. `<Plug>(AbcFormat)` reformats, with the count as bars per line.

## Other transforms

```vim
:[range]AbcRekey {key} [bars=N] [beam=METER:PATTERN] [nest=MODE] [nobeam]
:[range]AbcRebar {beats} [bars=N] [beam=METER:PATTERN] [nest=MODE] [nobeam]
```

- `:AbcRekey Gmin` sets every `K:` field to the given key (`C`, `Bb`, `F#`,
  `Cmin`, `Ador`, ...) and adds or removes accidentals so the tune sounds the same.
- `:AbcRebar 6` removes the existing barlines and redraws one every 6 beats,
  counted in units of the `M:` denominator.

Both default to the whole buffer and need an abc-tools version that includes
`abc_transform.py` (run `:AbcInstall` to update). Like transposing, they
reformat the text they touch.

## Voices

```vim
:[range]AbcExpandVoices [highest|lowest] [bars=N] [beam=METER:PATTERN] [nest=MODE] [nobeam]
:[range]AbcCollapseVoices [highest|lowest] [bars=N] [beam=METER:PATTERN] [nest=MODE] [nobeam]
```

- `:AbcExpandVoices` splits a single voice into several: chords and
  simultaneous notes are spread across voices, the highest note going to
  voice 1 (`lowest` reverses that). Chord symbols move to a separate `chords`
  voice that holds only rests and symbols.
- `:AbcCollapseVoices` merges the voices into one, turning notes that start
  together into chords and collecting the chord symbols. `highest` or
  `lowest` sets the order of the notes inside each chord.

## Instrument transposition

```vim
:[range]AbcInstrumentTranspose {concert|written} [bars=N] [beam=METER:PATTERN] [nest=MODE] [nobeam]
```

For transposing instruments (a Bb clarinet or trumpet, an Eb alto sax, ...),
this switches each voice between written and concert pitch by inverting the
transposition marker it already has. No amount is guessed:

- `concert` converts a voice whose `V:` line has `transpose=N` (written pitch):
  the notes go down `N` semitones, `transpose=N` is removed and
  `%%transpose -N` is added.
- `written` converts a voice with a `%%transpose M` comment (concert pitch):
  the notes go down `M` semitones, the comment is removed and `transpose=-M`
  is added to the `V:` line.

Voices that are already in the target mode, or have no marker, are left
alone. The key signature changes with the notes, so include the `K:` line in
the range, as with `:AbcRekey`.

These three commands need a version of abc-tools that has `collapse-voices`,
`expand-voices` and `instrument-transpose`.

`:AbcTranspose`, `:AbcRekey`, `:AbcRebar`, the voice and instrument commands
and the mappings all run `abc_transform.py`. You can call it directly with any
number of operations, which are applied left to right:

```vim
:[range]AbcTransform {operation ...}
:AbcTransform transpose -3 --flats rekey Cmin
:AbcTransform expand-voices --note-order lowest
:AbcTransform instrument-transpose concert
:AbcTransform --load ~/abc/my_transform.py transpose 2
```

`--load FILE` runs your own transformer; see `custom/bar_ramp.py` in abc-tools.

## Output formatting

Every transform rewrites the text it touches, and abc-tools lets you choose
how: how many bars go on each line, how notes are beamed, how parts and
voices are nested, and whether lines are padded so their bars line up. By
default there is one bar per line, beaming follows the meter (`6/8` is `3,3`,
`4/4` is `1,1,1,1`, `7/8` is `3,2,2`; a bar that doesn't fit the pattern, such
as a pickup, is left ungrouped), the part/voice order is left as it was, and
lines are not padded.

```vim
:[range]AbcFormat [bars=N] [beam=METER:PATTERN ...] [nest=MODE] [nobeam]
                  [align=MODE] [align-scope=SCOPE]
```

`:AbcFormat` only reformats, leaving the music unchanged. The same settings
work on `:AbcTranspose`, `:AbcRekey` and `:AbcRebar`:

- `bars=4` puts four bars on each line.
- `beam=7/8:3,2,2` sets the beam grouping for a meter. The pulses are counted
  in units of the meter's denominator and must add up to its numerator.
  `beam=4/4:none` leaves that meter ungrouped. Repeat `beam=` for several meters.
- `nobeam` turns off the default grouping for meters without a `beam=` entry.
- `nest=voices-in-parts` puts each part in one block, with each voice in its own
  block inside it. `nest=parts-in-voices` does the opposite. `nest=interleaved`
  puts each part in one block with the bars from all its voices interleaved line
  by line, each bar preceded by its `V:` field. `nest=as-is` leaves the order
  alone, which is the default. This changes only the layout, not the music.
- `align=bars` pads lines with spaces so the nth bar of each line starts in the
  same column. `align=beat-group` also lines up the beat groups inside each
  bar, for bars that have the same number of groups on every line (other bars
  are aligned as a whole). `align=none` is the default.
- `align-scope=consecutive` (the default) only lines up runs of consecutive
  music lines. Any other line between them (a `P:`, `V:` or `K:` field, a
  comment, lyrics, a blank line) starts a new run. `align-scope=global` gives
  every music line in the tune the same columns, even across such lines.

```abc
[V: Sop] CD EF GA Bc | c8  |
[V: B]   C2 C2 C2 C2 | G,8 |
```

Alignment is most useful with several bars per line, or with voices
interleaved (`nest=interleaved`), where it lines up the voices of each system.
Inline `[V: ...]` tags are padded so the music starts in the same column. It
needs an abc-tools with `--align`; run `:AbcInstall` to update.

There are also direct commands for the three nesting modes, with the range
defaulting to the whole buffer:

```vim
:[range]AbcNestVoicesInParts
:[range]AbcNestPartsInVoices
:[range]AbcNestInterleaved
```

They keep the bars and beam settings above and add `!` support like the other
commands to do the opposite of `include_headers`.

This nesting is independent of the folding `nesting` setting described below.

With `:AbcTransform`, use abc-tools' own flags: `--bars-per-line N`,
`--beam METER:PATTERN`, `--no-beam`, `--nest MODE`, `--align MODE` and
`--align-scope SCOPE`.

### Per-file settings

Put a comment line anywhere in the file (the top is the usual place) with the
same words:

```abc
% abc.nvim: bars=4 beam=7/8:3,2,2 beam=4/4:none nest=voices-in-parts align=beat-group align-scope=global
X:1
M:7/8
```

It's an ordinary ABC comment, so other tools ignore it. The whole buffer is
read, so it applies to a range that doesn't include the comment. Several
comment lines are combined, with later ones winning. An invalid setting is
reported and skipped. The settings are per file, not per tune.

You can also set `vim.b.abc_format` (a table with the same keys as the
`format` option below), for example from an `ftplugin` or autocmd.

Settings are combined from these sources, each one overriding the previous:

1. `format` in `setup()`
2. `vim.b.abc_format`
3. `% abc.nvim:` comments in the file
4. words typed on the command

`beam` entries merge per meter, so a file that sets only `7/8` keeps your
default for `6/8`. `:AbcFormatInfo` shows the settings in effect for the
buffer and where each one came from.

## Folding

Folding is off until you turn it on:

```lua
require("abc").setup({ fold = { enable = true } })
```

In abc buffers this sets `foldmethod=expr` (with a matching `foldexpr` and
`foldtext`) for the window. It doesn't change `foldlevel`, so use
`foldlevelstart=99`, `zR` or similar if you want folds open to begin with.

The folds nest, outermost first:

- **tune**: from `X:` to the blank line.
- **header** (off by default): the fields from after `X:` up to `K:`.
- **part**: from a `P:` line, or inline `[P:...]`, up to the next one.
- **voice**: from a `V:` line, or inline `[V:...]` at the start of a line, up
  to the next one. `V:` lines in the header are only definitions and don't
  start folds. The fold text uses the voice's `name="..."`, taken from the
  header definition if the body line doesn't have one.

Which of parts and voices is the outer level varies between files, so it is
worked out for each tune. With `nesting = "auto"`, voices are outermost when the
same parts repeat under each voice while each voice appears only once (`V:1`,
`P:A`, `P:B`, `V:2`, `P:A`, `P:B`); otherwise parts are outermost (`P:A`, `V:1`,
`V:2`, `P:B`, `V:1`, `V:2`). If voices alternate every system, you get one
small fold per voice per system. Force the choice with `nesting = "parts-first"`
or `"voices-first"`.

```lua
fold = {
  enable = false,
  tune = true,
  header = false,
  part = true,
  voice = true,
  nesting = "auto", -- or "parts-first" / "voices-first"
}
```

These can be overridden for a buffer with `vim.b.abc_fold` (same keys), or in
the file with the same `% abc.nvim:` comment used for formatting: `nofold`
turns folding off for that file and `fold=voices-first` forces the nesting.

Interleaved voices can't be folded as one region, so there's also:

```vim
:[range]AbcFold voice=2
:[range]AbcFold part=B
:[range]AbcFold! voice=2
```

This closes every fold for that voice or part (with `!`, opens them), within
the range, which defaults to the whole buffer. It completes the ids found in
the buffer. These are ordinary folds, so edits and the transform commands can
reset the open/closed state of lines they rewrite. A one-line fold can't be
closed and is left alone.

## Ranges and header context

Transforming or playing part of a tune needs the tune's header: the meter,
default note length and key decide which notes get accidentals, where bars
fall and how fast it plays. When a range starts partway through a tune, the
plugin sends the info fields (`X:`, `T:`, `M:`, `L:`, `K:`, ... but not lyrics)
from the tune's `X:` line up to the range as context, then removes them from
the result, so only the range is replaced. `K:` lines on their own line earlier
in the tune are included too; inline `[K:...]` fields are not.

Context is skipped when the range starts at an `X:` line. To turn it off, set
`include_headers = false`, or add `!` to a command to do the opposite of the
setting for that run: `:7,9AbcRekey! C`.

The context is not written back, so a range that doesn't include its `K:`
line keeps the old key signature. Transposing handles this by keeping the key
and adding accidentals (see above).

## Playing

```vim
:[range]AbcPlay [abc2wav options]
:AbcStop
```

`:AbcPlay` renders the range (default the whole buffer) to a wav file with
`abc2wav.py` and plays it. Options are passed to `abc2wav.py`, e.g.
`:AbcPlay --tune 2 --wave triangle`. Starting a new one stops the previous.
`:AbcStop` stops playback.

The `wav_player` setting decides how the wav is played. The default,
`":AbcPlayWav"`, runs `:AbcPlayWav {file}`, which uses the first of `paplay`,
`pw-play`, `aplay`, `afplay`, `ffplay`, `mpv`, `play` and `cvlc` it finds. Other values:

```lua
wav_player = ":MyCommand"                  -- an Ex command, given the file
wav_player = { "mpv", "--no-video" }       -- a command; the file is appended
wav_player = "afplay"                      -- same, with no options
wav_player = function(file) ... end        -- your own function
```

## Configuration

```lua
require("abc").setup({
  python = "python3",
  wav_player = ":AbcPlayWav",
  include_headers = true,
  format = {
    bars = nil,                      -- bars per line (abc-tools default: 1)
    beam = { ["7/8"] = "3,2,2" },    -- beam grouping per meter; "none" disables
    auto_beam = true,                -- false: only group meters listed in `beam`
    nest = nil,                      -- "voices-in-parts", "parts-in-voices", ...
    align = nil,                     -- "none" | "bars" | "beat-group"
    align_scope = nil,               -- "consecutive" | "global"
  },
  fold = { enable = false },         -- see Folding for the other keys
  abc_tools_repo = "https://github.com/donuk/abc-tools.git",
  abc_tools_dir = vim.fn.stdpath("data") .. "/abc.nvim/abc-tools",
})
```

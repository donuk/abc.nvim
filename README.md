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
:[range]AbcTranspose {amount} [diatonic] [flats]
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
| `<leader>ap`        | `:AbcPlay` (range is the selection)         |
| `<leader>as`        | `:AbcStop`                                  |

The plugin calls `setup_mappings("<leader>a")` from `after/plugin/abc.lua`, so
these are bound by default. Call it with a different prefix, or map the
`<Plug>`s yourself if you want something else. `<Plug>(AbcTransposeUp)` and
`<Plug>(AbcTransposeDown)` do the chromatic transposes,
`<Plug>(AbcTransposeDiatonicUp)` and `<Plug>(AbcTransposeDiatonicDown)` the
diatonic ones.

## Other transforms

```vim
:[range]AbcRekey {key}
:[range]AbcRebar {beats}
```

- `:AbcRekey Gmin` sets every `K:` field to the given key (`C`, `Bb`, `F#`,
  `Cmin`, `Ador`, ...) and adds or removes accidentals so the tune sounds the same.
- `:AbcRebar 6` removes the existing barlines and redraws one every 6 beats,
  counted in units of the `M:` denominator.

Both default to the whole buffer and need an abc-tools version that includes
`abc_transform.py` (run `:AbcInstall` to update). Like transposing, they
reformat the text they touch.

`:AbcTranspose`, `:AbcRekey`, `:AbcRebar` and the mappings all run
`abc_transform.py`. You can call it directly with any number of operations,
which are applied left to right:

```vim
:[range]AbcTransform {operation ...}
:AbcTransform transpose -3 --flats rekey Cmin
:AbcTransform --load ~/abc/my_transform.py transpose 2
```

`--load FILE` runs your own transformer; see `custom/bar_ramp.py` in abc-tools.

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
line keeps the old key signature. Transposing part of a tune therefore still
needs the `K:` line in the range, or the key won't match the notes.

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
  abc_tools_repo = "https://github.com/donuk/abc-tools.git",
  abc_tools_dir = vim.fn.stdpath("data") .. "/abc.nvim/abc-tools",
})
```

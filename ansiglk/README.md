# AnsiGlk

A Glk library that draws to a truecolor ANSI terminal, and `glulxe-ansi`, the
Glulxe interpreter built on it. It plays any Glulx game (`.ulx`) in the
terminal. It also supports the Gargoyle text colour extension, so a game can
give every character cell its own 24-bit foreground and background. Use upper
half blocks (`▀`) and you have a pixel display two pixels per cell.

## Build and run

    make                       # builds glulxe-ansi (and libansiglk.a)
    ./glulxe-ansi game.ulx

The Glulxe source comes from `../inform/inform6/Tests/Assistants/dumb-glulx/glulxe`
(fetched by `make toolchain` at the top level) and is compiled here without
modifying it. Use `make GLULXE_SRC=/path/to/glulxe` to build against another
copy. Object files go in `obj/`.

Needs a terminal with truecolor. Synchronized updates (`CSI ?2026`) are used
when the terminal supports them and are harmlessly ignored otherwise.

## Keys

- Line input: Left/Right, Home/End (or Ctrl-A/Ctrl-E), Backspace, Delete,
  Ctrl-U (clear), Ctrl-K (delete to end), Up/Down (history).
- PgUp/PgDn: scroll back through the story text.
- `-- MORE --`: any key shows the next page.
- Ctrl-L: redraw the screen. Ctrl-C: quit at once (the terminal is restored).

## What it implements

- Glk 0.7.5 windows: text buffers (word wrap, scrollback, paging), text grids,
  blank and pair windows with fixed and proportional splits. There are no
  borders, and no graphics windows.
- Styles and style hints: weight, oblique, text and background colour,
  reverse. Size, justification and indentation are ignored.
- Gargoyle extension: `garglk_set_zcolors` ($1100), `garglk_set_zcolors_stream`
  ($1101), `garglk_set_reversevideo` ($1102), `garglk_set_reversevideo_stream`
  ($1103). Gestalt $1100 returns 1.
- Timers, single-key input (including function and arrow keys), line input
  with echo control and terminators, resize (evtype_Arrange), Unicode output.
- Files, streams, Unicode tables, blorb resources and the dispatch layer come
  from CheapGlk 1.0.6 by Andrew Plotkin (see LICENSE).
- No sound, images, hyperlinks or mouse.

Library warnings (a game misusing Glk) are written to the file named by
`$ANSIGLK_LOG`, if set, never to the screen.

## Files

- `agscreen.c`: tty raw mode, signals, cell framebuffer, diffed truecolor
  output, key decoding.
- `agwindow.c`: the window tree, styles, Gargoyle colours, rendering, line
  editing.
- `agevent.c`: `glk_select`, timers, paging, prompts, exit.
- `aggestal.c`, `main.c`: gestalt and startup.
- `cg*.c`, `gi_*.c`: from CheapGlk (`cgstream.c` and `cgfref.c` are patched to
  send window output and file prompts through AnsiGlk).

## Testing tools

- `tools/ptyrun.py` runs a program in a pseudo-terminal of a given size and
  feeds it scripted keys, waits, marks and resizes, saving the raw output.
- `tools/ansishot.py` replays that output through a small terminal emulator
  and writes a plain-text dump, and a PNG screenshot if Pillow is
  installed, at any mark. `scripts/smoke-test.sh` at the top level uses both.

Example:

    python3 tools/ptyrun.py --cols 100 --rows 30 --out /tmp/cap \
        --step w500 --step 'kboing\r' --step w2000 --step mshot \
        -- ./glulxe-ansi ../build/Boing.ulx
    python3 tools/ansishot.py /tmp/cap 100 30 /tmp/shot shot

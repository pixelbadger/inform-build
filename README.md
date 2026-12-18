# Inform on a truecolor terminal

Inform 7 games that draw pixel graphics in the terminal, and the interpreter
that makes it possible.

- **AnsiGlk** (`ansiglk/`): a Glk library that renders to a truecolor ANSI
  terminal, and `glulxe-ansi`, the Glulxe interpreter built on it. It
  supports the Gargoyle text colour extension, so a game can give every
  character cell its own 24-bit colours; with upper half blocks (`▀`) each
  cell is two pixels. See [ansiglk/README.md](ansiglk/README.md).
- **The Amiga** (`projects/Boing.inform`): a one-room Inform 7 story with an
  Amiga 1000 on the desk. Switch it on for a Workbench menu of three
  programs, all written in Inform 6 inside the story:
  1. **Boing**: the bouncing-ball demo.
  2. **Invaders**: an original fixed shooter (`INVADERS`).
  3. **Brass Halls**: an original first-person raycast shooter in a
     clockwork fortress (`BRASS`). Its source and floor maps are in
     `projects/brass-halls/`, built into an Inform 7 extension.
- **Glk Probe** (`projects/GlkProbe.inform`): reports what the running
  interpreter's Glk library can draw.

## Build

Needs git, make, a C compiler and Python 3 (Pillow is optional, for test
screenshots).

    make            # first run fetches and builds the Inform toolchain
    make test       # smoke tests in a pseudo-terminal
    make play       # or: ansiglk/glulxe-ansi build/Boing.ulx

The first `make` clones [inweb](https://github.com/ganelson/inweb) v7.2.0,
[intest](https://github.com/ganelson/intest) v2.1.0 and
[inform](https://github.com/ganelson/inform) v10.1.2 next to this file and
builds them (`scripts/bootstrap-toolchain.sh`, about 700 MB). They are not
part of this repository. AnsiGlk compiles the Glulxe source that ships inside
the inform checkout.

| Target | Does |
| --- | --- |
| `make toolchain` | fetch and build the Inform toolchain |
| `make interpreter` | build `ansiglk/glulxe-ansi` |
| `make games` | build `build/Boing.ulx` and `build/GlkProbe.ulx` |
| `make test` | run `scripts/smoke-test.sh` |
| `make clean` | remove build output (keeps the toolchain) |

To compile any other Inform 7 project with the same toolchain:

    scripts/i7c.sh path/to/Project.inform out.ulx

## Playing

Use a terminal with truecolor support. The games need at least 80×27
(Invaders) or 48×16 (Brass Halls); bigger is better, and they rescale when
the window is resized.

- **Boing**: Space pauses, Q quits.
- **Invaders**: Left/Right (or A/D) move, Space fires, P pauses, Q quits,
  R plays again.
- **Brass Halls**: Up/Down (W/S) walk, Left/Right turn, A/D strafe, Space
  fires, E or Enter opens doors and works the lift, P pauses, Q quits,
  R retries a floor.

Glk has no key-release events, so held keys rely on the terminal's
autorepeat.

## Layout

    ansiglk/                 the Glk library, interpreter and pty test tools
    projects/Boing.inform/   the Amiga story
    projects/brass-halls/    Brass Halls source, floor maps, extension builder
    projects/GlkProbe.inform/
    scripts/                 bootstrap, Inform compile wrapper, smoke test

## Licences

AnsiGlk contains code from CheapGlk by Andrew Plotkin, under the MIT licence
in `ansiglk/LICENSE`; `glulxe-ansi` links Glulxe, also by Andrew Plotkin
under the MIT licence. The Inform toolchain is under the Artistic License
2.0 and is fetched, not included.

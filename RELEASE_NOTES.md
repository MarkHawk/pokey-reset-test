# pokeyreset v1.0

First release of the POKEY reset test for Atari 400, 800, XL and XE computers. It measures
what a real POKEY returns from RANDOM after the reset sequence the arcade game Battlezone uses
at game start (see README.md).

## Release files

| File | What it is | SHA-256 |
|---|---|---|
| `pokeyreset.atr` | bootable single-density disk image, no DOS | `709e321689ead1119178dab4b90eacc3a0e8903efbc1f3239e6d074dff6b0c89` |
| `pokeyreset.xex` | binary load file for DOS, flash carts and SD loaders | `c5323bfca994a5f34d71f2ec533dc90afdf7db567d4423a87f86add76ca508b3` |

## What it does

- Sweep: RANDOM at every clock from 20 to 260 after `SKCTL = 7`, 64 trials each, with
  Battlezone's 56-clock reset gap.
- Battlezone mode: the game's three reads (42, 96, and 219 or 221 clocks), 1,048,576 trials,
  every distinct triple counted, with the TEMP1 value each would give the game.
- Classifies the chip's behaviour with the same rules as `tools/pokeymodel.py --sweep`, and says
  whether it would trigger the Battlezone score bug.
- Results screen and raw data screen (SELECT), with checksums so a photo can be checked.

## Requirements and limits

- Any stock 400/800/XL/XE/XEGS with 16 KB or more, PAL or NTSC.
- Not for CPU accelerators or 65C816 upgrades (different timing).
- The keyboard cannot stop the test, because each trial resets POKEY: use START, SELECT or
  OPTION.
- Results are not saved to disk; please photograph the screens.

## How it was checked

- `tools/timing.py check` runs the assembled trial code through a cycle model of the machine
  (refresh DMA and WSYNC as described in the Altirra Hardware Reference Manual) and confirms
  every SKCTL write and RANDOM read lands on its target clock: all 241 sweep clocks and both
  Battlezone variants (`docs/TIMING.md`).
- Run in MAME 0.285 (`a800xl`): the program completes (12 minutes of emulated time) and reports
  "EMULATOR LAG, NOT A CHIP". MAME holds RANDOM between internal updates, so it cannot answer
  the question.
- Not yet run on a real machine. That is what this release is for.

Built with Claude's help (Anthropic's AI assistant). MIT licence.

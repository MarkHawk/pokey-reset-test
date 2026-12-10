# The Battlezone Bug Hunt (pokeyreset) v1.0 preview (pre-release)

**Preview: tested in MAME only; first real-hardware results wanted.** It has not yet run on
Altirra or on a real machine.

A preview release of a POKEY test for Atari 400, 800, XL and XE computers. It measures what a real
POKEY returns from RANDOM after the reset sequence the arcade game Battlezone (1980) uses at game
start, and says on screen whether that chip could have caused Battlezone's million-point score bug.
See README.md.

These are the version 1.0 builds (the title screen says V1.0), released as a preview until
results from real machines come in. They are the exact files that went through the checks below.

## Release files

| File | What it is | SHA-256 |
|---|---|---|
| `pokeyreset.xex` | program file for SD loaders, flash carts and DOS | `d9885f7f0a89f3c6924f4a656a67743a6942c2e3b7468e33d00a2cfa42bc7acd` |
| `pokeyreset.atr` | bootable single-density disk image, no DOS | `e78ead546bbba635e5c477f65af5951635fa5e8e6b971e57c09c1a2430b3cf53` |

## What it does

- Title screen ("THE BATTLEZONE BUG HUNT"), which starts the scan after 5 seconds or on START.
- The sweep: RANDOM at every clock from 20 to 260 after `SKCTL = 7`, 64 trials each, with
  Battlezone's 56-clock reset gap. It takes about 15 seconds, with a progress bar. No sound.
- A verdict screen: INNOCENT, MATCH, RARE or EMULATOR DETECTED. Each shows a 14-character result
  code and the key readings, with wireframe graphics and a low chiptune of the 1812 Overture's cannon
  section, the anthem with its 11 cannon shots (siren, explosion and the full 19 s version, ending on a
  deep explosion, on a MATCH). Each asks for a photograph first.
- Deep scan (START, about 15 minutes): Battlezone's three reads (42, 96, and 219 or 221 clocks),
  1,048,576 trials, every distinct triple counted with the TEMP1 value it gives the game, in total
  and minute by minute (minutes counted in video frames), so drift as the chip warms up shows.
  The verdict screen asks for it when the sweep varied at clocks 90-100 or 215-225, or the chip is
  RARE; otherwise it is optional. START stops it early (marked INCOMPLETE). Afterwards one screen
  shows the verdict, the key readings and the deep scan's counts, with a 16-character code that
  covers both scans (complete or not, trials run, TEMP1=$88 count). The sweep's data is kept,
  untouched, through the deep scan.
- A raw-data page (SELECT) with all 241 readings and checksums. `tools/pokeymodel.py --code` and
  `--sweep` decode and check what people post.

## Requirements and limits

- Any stock 400/800/XL/XE/XEGS with **32K** or more, PAL or NTSC. On a 16K machine it says so
  and stops.
- Not for CPU accelerators or 65C816 upgrades (different timing).
- Only the console keys work: the sweep ignores all keys and always completes; START, SELECT and
  OPTION act only on the verdict screens and pages. Each trial resets POKEY, which also scans the
  keyboard. RESET restarts the program from its title.
- Nothing is saved to disk. Please post the code or a photo.

## How it was checked

- `tools/timing.py check` runs the assembled trial code through a cycle model of the machine
  (refresh DMA and WSYNC as described in the Altirra Hardware Reference Manual) and confirms
  every SKCTL write and RANDOM read lands on its target clock: all 241 sweep clocks and both
  Battlezone variants (`docs/TIMING.md`).
- Two builds from the same source give the same SHA-256 for both files.
- MAME 0.285, `a800xl` (NTSC): EMULATOR DETECTED, code D224U-D455C-FW9D (11 distinct values, 177 clocks varied; the code changes a little between runs, as MAME's lag does). START, SELECT, OPTION and SPACE pressed during the sweep changed nothing (241 of 241 clocks, 9.8 s). SELECT and OPTION did not stop the deep scan, which ran all 1,048,576 trials in 13.6 emulated minutes: TEMP1 $88 in 0 trials, combined code M224-U8NV-ZZW2-25NY. The sweep data was byte for byte the same after the deep scan. START at 200,003 trials stopped it: INCOMPLETE: 200004 OF 1,048,576 TRIALS, and `pokeymodel.py --code` reports it incomplete.
- MAME, `a800xlp` (PAL): PAL is detected. The MATCH tune lasts 18.8 s on PAL and on NTSC (18.9 s
  in the score) and starts about 4.2 s after the verdict on both. All 22 lead notes were checked
  for pitch in the recordings on both, and the closing explosion is there on both.
- MAME, RESET: RESET on the verdict screen, the title, during the scan, on the raw data page and during the deep scan brought back the title each time, and the scan then ran to a fresh verdict, on an `a800xl`, an `a600xl` with 32K (the character set survives the OS clearing its screen) and an `a800` with 48K. MAME has no RESET input for these machines, so the check does what the key does (6502 reset on XL, the OS warm start on 400/800).
- MAME, `a400` with 16K: "POKEYRESET NEEDS 32K OF MEMORY OR MORE", in the machine's own characters, and it stops.
- Example builds (`FORCE=0` to `3 ./build.sh`) force each verdict for the README pictures and the
  MATCH video. They say "EXAMPLE BUILD" on screen.
- Not yet run on Altirra or on a real machine. That is what this preview is for.

Built with Claude's help (Anthropic's AI assistant). Music: Tchaikovsky, 1812 Overture (1880),
chiptune arrangement for POKEY written for this program. MIT licence.

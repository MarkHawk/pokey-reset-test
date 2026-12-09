# POKEY reset test for Atari 8-bit computers

`pokeyreset` is a small program for the Atari 400, 800, XL and XE. It measures what a real
POKEY chip returns from its RANDOM register in the first few hundred clock cycles after the
chip is reset. Download it from the release page: `pokeyreset.xex` or `pokeyreset.atr`.
**If you own one of these machines, a photo of its screen would help answer an open question
about an arcade game.**

## What it tests

Atari's arcade game Battlezone (1980) has a rare, long-reported bug: now and then a cabinet
shows a score in the millions that nobody earned. The investigation in
[battlezone-score-bug](https://github.com/MarkHawk/battlezone-score-bug) (to be published)
found a race in the game's start-up code that can write a stray value into the top byte of
the score. It can do that only if the POKEY chip returns particular values from RANDOM just
after the game resets it. That depends on exactly how a real chip behaves on the clock cycles
after the reset. Emulators do not reproduce that, and we have not found it measured in the
sources we checked.

Your Atari has the same POKEY chip, running at the same speed as its 6502 processor, so it can
answer the question. The program repeats the game's reset sequence thousands of times and
reads RANDOM at every clock from 20 to 260 cycles afterwards. Because the chip's random-number
generator runs a fixed, known sequence after a reset, those readings show exactly how the chip
behaves. The program then repeats the game's own three reads a million times. It works out
whether your chip's values would trigger the bug, and prints the answer on screen. Nothing is
written to disk and nothing is changed in the machine: switch it off when you are done.

## What you need

- Any Atari 400, 800, 1200XL, 600XL, 800XL, 65XE, 130XE, 800XE or XEGS, PAL or NTSC, with at
  least 16 KB of memory. No cartridge, no BASIC and no DOS are needed.
- One way to load a file (below).
- About 7 to 12 minutes, and a camera or phone.

Please run it on a stock machine. CPU accelerators and 65C816 upgrades change the timing and
will give a meaningless result.

## How to load it

Use `pokeyreset.atr` (a bootable disk image) or `pokeyreset.xex` (a program file), whichever
your setup takes.

| Setup | What to do |
|---|---|
| SIO2SD, SDrive-MAX or a similar SD-card drive | Copy `pokeyreset.atr` to the card, mount it as D1: and switch on. |
| FujiNet | Put `pokeyreset.atr` on a TNFS host or SD card, mount it in slot 1 and boot. |
| RespeQt or AspeQt with an SIO2PC or SIO2USB cable | Mount `pokeyreset.atr` as D1: and switch the Atari on; or use the program's "boot executable" option with `pokeyreset.xex`. |
| A flash cartridge or loader that runs `.xex` files | Load `pokeyreset.xex` from its menu. |
| A real disk drive | Write `pokeyreset.atr` to a floppy (for example with RespeQt's "save to disk" feature), then boot from it with nothing else attached. |
| From DOS | Load `pokeyreset.xex` with your DOS's binary load command (DOS 2.5: option L). |
| Altirra (Windows), for a dry run | File > Boot Image, choose `pokeyreset.atr`. Altirra's built-in operating system is enough. |

The program starts by itself. Do not touch the keyboard while it runs.

## How long it takes

1. **Sweep**: about 5 seconds after loading. The top line counts clocks 20 to 260.
2. **Battlezone mode**: 1,048,576 trials. On a real machine this should take about 7 minutes:
   that figure comes from the cycle counts and has not yet been timed on hardware. In MAME it
   takes 12 minutes of emulated time, because MAME handles WSYNC differently. The top lines
   show the count. START, SELECT or OPTION stops it early. The keyboard cannot be used during
   the test, because every trial resets POKEY, and POKEY scans the keyboard.
3. **Analysis**: up to 10 seconds, then the results screen appears.

## What to send back

Please photograph or copy back:

1. **The whole results screen** (the one that appears at the end). Make sure every line can be
   read, especially the two highlighted lines.
2. Press **SELECT**, then photograph the **raw data screen** as well. Press SELECT again to go
   back. With these two photos we can rebuild your full measurement.
3. Your **machine model** (for example 800XL), and whether it is **PAL or NTSC** (the program
   shows what it detected on the second line).
4. If you can see it without taking anything apart, the **markings on the POKEY chip** (a
   40-pin chip, usually marked C012294 with a date code). Please don't open your machine just
   for this.

If you can, press START to run it a second time and say whether anything changed. A run once
the machine has been on for an hour or more is also useful.

Post the photos in the forum thread, or open an issue in this repository.

## Reading the results screen

The layout below is an illustration, not a real result:

```
BATTLEZONE POKEY RESET TEST  V1.0
NTSC XL/XE
SWEEP 20-260 X64: 241 STEADY   0 VARIED
VARIED AT: NONE
CLK 92-100: FF FF FF FF FF FF FF FF FF
CLK217-225: FF FF FF FF FF FF FF FF FF
 BEHAVIOUR: OFFSET -2 CLOCKS                 (highlighted)
MATCHES 241 OF 241 AT OFFSET -2
ANGLE(96) $B3 HALVE(219/221) $8F/$A3
 DANGEROUS: TEMP1=$88 ON BIT 6 STARTS        (highlighted)
SWEEP CODES V-1350 N-C689

BATTLEZONE MODE, TRIALS 1048576
 R1 R2 R3 CLK    COUNT TEMP1(B6)
 FF B3 A3 221   524288   88 <<<
 FF B3 8F 219   524288   88 <<<

 TEMP1=$88 (SCORE CORRUPTING): 1048576       (highlighted)

START: RUN AGAIN   SELECT: RAW DATA
```

- **SWEEP**: how many of the 241 clocks gave the same value in all 64 trials ("steady"). On a
  real chip we expect nearly all of them to be steady.
- **BEHAVIOUR** compares the sweep with the known sequence of POKEY's random-number generator
  after a reset, and names the closest fit, using the same rules as `tools/pokeymodel.py`:
  - `EXACT (OFFSET 0)` or `OFFSET d CLOCKS`: the chip gives the value from the reset state,
    shifted by d clocks, every time;
  - `EDGE a/b CLOCKS`: mostly offset a, sometimes one clock later;
  - `OTHER START STATE n`: the chip starts its sequence from a different point;
  - `FREE-RUNNING, NO RESET`: the values change from trial to trial;
  - `EMULATOR LAG, NOT A CHIP`: values held over many clocks, which is what an emulator that
    updates POKEY only now and then produces;
  - `NO FIT`: something else. The raw data screen then matters most.
- **DANGEROUS / NOT DANGEROUS** uses the sweep's own values at clocks 96 and 219/221, the two
  reads that decide the game's TEMP1 value. `$88` is the value that sends the stray write into
  the score.
- **BATTLEZONE MODE** shows the game's three reads exactly as the game makes them (42, 96, and
  219 or 221 clocks after the reset), counted over a million trials. The highlighted
  `TEMP1=$88` line is how many of those trials would have corrupted the score on a Battlezone
  board (for the half of starts where the game's own timer bit is set).
- **SWEEP CODES** are checksums of the sweep. They let us check a typed-in copy of the raw data
  screen.

## The emulator result

In MAME 0.285, emulating an NTSC 800XL, the program runs to the end and reports
**EMULATOR LAG, NOT A CHIP**:

![pokeyreset results screen in MAME 0.285 (a800xl)](media/mame-a800xl-results.png)

![pokeyreset raw data screen in MAME 0.285 (a800xl)](media/mame-a800xl-raw.png)

- The sweep holds a few values over long runs of clocks: $FF up to clock 53, then $07, $0F,
  $31, $0E, $43 and $47. That is only 11 distinct values in 241 clocks. Every one is the value
  the polynomial had at some earlier clock. On a real chip RANDOM changes on almost every
  clock: every possible alignment gives over 100 distinct values in this range.
- 178 of the 241 clocks varied between trials, because the point where MAME last updated POKEY
  moves a little from trial to trial.
- In Battlezone mode the commonest triples were `FF 3F 0C` and `FF 1F 86`, giving TEMP1 $8D,
  never $88.
- The full data is in `docs/mame-a800xl-sweep.txt` and `docs/mame-a800xl-battlezone.txt`.


**What Altirra should show.** Altirra emulates POKEY clock by clock, and its manual says the
polynomial "begins counting immediately" when SKCTL leaves the reset state. So in Altirra we
expect a steady sweep (few or no varied clocks) that fits the reset sequence at one fixed
offset: `EXACT (OFFSET 0)` or `OFFSET d CLOCKS`. The offset tells us how Altirra's model lines up
with MAME's sequence. Only an offset of −2 would make it `DANGEROUS`. We have not run Altirra
ourselves.

Emulators can differ from chips. MAME's POKEY works out RANDOM only when the emulator brings
the chip up to date, not on every clock, so a read returns the value from the last update. That
is fine for games, which only want a random number, but not for a test like this. The same lag
made MAME's Battlezone give $FF, $FF, $EC for the game's three reads, which is why the
question can't be settled in an emulator. Altirra models POKEY much more closely, from
measurements on real machines, so its result is a useful dry run and a prediction, but only a
real chip settles it.

## How it works

- The program takes the machine over: interrupts off, sound off, AUDCTL = 0 (17-bit
  polynomial, as Battlezone uses).
- Each trial starts with `INC WSYNC` twice, so it always starts at the same point of a scan
  line. It then writes SKCTL = 0, waits 56 clocks (Battlezone's gap between its two SKCTL
  writes), writes SKCTL = 7 and reads RANDOM after a delay set from a table.
- Display DMA is on only for the two status lines at the top of the screen. Trials run only on
  scan lines below them, where the only DMA is ANTIC's memory refresh: nine cycles a line, on
  horizontal cycles 25, 29, ..., 57. The delay tables allow for those stolen cycles, so each read
  lands on its target clock. [docs/TIMING.md](docs/TIMING.md) proves this for every delay, from
  the assembled program bytes.
- "Clock k" is counted as in the Battlezone measurements: from the write cycle of `STA SKCTL`
  (#7) to the read cycle of `LDA RANDOM`.
- The analysis does not depend on the timing being perfect. After a reset the polynomial runs a
  fixed sequence, so aligning the sweep with that sequence shows which clock each read actually
  latched, stolen cycles included.

## Building it yourself

You need cc65 (ca65 and ld65, version 2.18 or later) and Python 3.

```
./build.sh                       # or CC65_BIN=/path/to/cc65/bin ./build.sh
```

This regenerates `src/timing.inc`, assembles `dist/pokeyreset.xex` and `dist/pokeyreset.atr`,
checks the timing of the assembled code and rewrites `docs/TIMING.md`. To analyse a sweep on a
PC, from the typed-in raw data screen or from the file `tools/mame_check.sh` writes:

```
python3 tools/pokeymodel.py --sweep sweep.txt
python3 tools/pokeymodel.py --identify FF EC E8      # just the three Battlezone reads
```

`tools/mame_check.sh a800xl OUT` runs the program in MAME and saves both screens. You need your
own copy of the Atari BIOS files for MAME. None are included here.

## Files

| Path | What it is |
|---|---|
| `dist/pokeyreset.xex`, `dist/pokeyreset.atr` | the program, ready to run |
| `src/` | 6502 source (ca65), register names, linker configurations |
| `tools/timing.py` | cycle model: makes the delay tables and checks the assembled code |
| `tools/mkatr.py` | builds the bootable disk image |
| `tools/pokeymodel.py` | the POKEY model and sweep analysis (copy from the investigation) |
| `tools/mame_check.sh`, `tools/mame_check.lua` | the MAME run |
| `docs/TIMING.md` | timing proof, generated |
| `docs/forum-post.md` | draft of the forum post |
| `docs/mame-a800xl-*.txt`, `media/` | the MAME result: sweep, Battlezone triples, screenshots |

## Credits and licence

Built by Mark Hawkings with Claude's help (Anthropic's AI assistant), which wrote most of the
code and text. Timing facts come from the
[Altirra Hardware Reference Manual](https://www.virtualdub.org/downloads/Altirra%20Hardware%20Reference%20Manual.pdf)
by Avery Lee. All code is original; nothing from the Battlezone ROMs or the Atari operating
system is included. MIT licence: see [LICENSE](LICENSE).

# The Battlezone Bug Hunt: a POKEY test for Atari 8-bit computers

**Current version: v1.2. Checked in MAME 0.285; real-hardware results wanted.**

**About the name.** POKEY has no true reset. "Reset" in this project's name means the SKCTL
sequence Battlezone uses: SKCTL = 0 puts POKEY into INIT, and SKCTL = 7 releases it. The test
measures RANDOM after the chip leaves INIT.

In 1980, Atari's Battlezone arcade machines sometimes showed impossible scores in the millions.
Even Atari could never reproduce it. An investigation of the game code found a race in its
start-up code that can cause it, but only if the POKEY sound chip behaves in a particular way
just after a reset. Your Atari 400, 800, XL or XE has the same chip, reset the same way. This
program asks your POKEY the question in about 30 seconds, tells you the answer on screen, and
gives you a short code to post. **One good result from a real Atari settles the question for
every machine; further results check it and catch faulty chips. Every result helps, "innocent"
ones included.**

<img src="media/title.png" width="504" alt="MAME: the title screen, THE BATTLEZONE BUG HUNT, a wireframe tank, hills and a radar">

## How to run it

1. **Download v1.2:** [pokeyreset.xex](https://github.com/MarkHawk/pokey-reset-test/releases/download/v1.2/pokeyreset.xex) or [pokeyreset.atr](https://github.com/MarkHawk/pokey-reset-test/releases/download/v1.2/pokeyreset.atr).
2. **Load it** like any game:
   - **SDrive-MAX, SIO2SD and other SD-card drives:** copy `pokeyreset.atr` to the card,
     mount it as D1: and switch on (or pick `pokeyreset.xex` if your drive loads .xex files).
   - **FujiNet:** mount `pokeyreset.atr` in slot 1 and boot.
   - **Flash cartridge (AVG, SIDE, Ultimate and similar):** choose `pokeyreset.xex` from its
     menu.
   - **PC link (SIO2PC, SIO2USB with RespeQt or AspeQt):** mount `pokeyreset.atr` as D1: and
     switch on.
   - **Real disk drive:** write `pokeyreset.atr` to a floppy and boot from it.
   - **DOS:** binary-load `pokeyreset.xex` (DOS 2.5: option L).
3. **Wait for the verdict, then photograph it.** The title stays up for 5 seconds (press START
   to skip it). Then the scan takes about 15 seconds. It ignores every key, so you can't spoil
   it, and the silence is normal: the test puts the sound chip into INIT and releases it thousands of times, so it can't
   play anything until it's done. At the end the screen goes blank for about a fifth of a second
   while the 9-bit check runs. When the verdict appears, **take a photo of the screen** before
   pressing anything.

You need an Atari with **32K of memory or more**: any XL or XE except a 600XL without a memory
upgrade, or a 400 or 800 with 32K or more. PAL and NTSC both work. On a 16K machine the program
just says it needs 32K.

## What the screens mean

When the scan finishes you get one of four verdicts, with a short tune. Each one says
**PHOTOGRAPH THIS SCREEN FIRST**, so the quick result is saved before anything else happens. These pictures are
from v1.2 in the MAME emulator (0.285). MAME-LIKE is a real MAME result (labelled MAME). The other
three were made with example builds that force the verdict (they say EXAMPLE BUILD), so the numbers
on them are not real results. Every result screen shows the release, **V1.2**, at the bottom right.

| | |
|---|---|
| <img src="media/verdict-innocent.png" width="400" alt="Example build: YOUR POKEY IS INNOCENT, on green"> | **YOUR POKEY IS INNOCENT** (green). Your chip leaves its reset at an offset that can't give the bad value. Since the reset is the same on every working chip, a Battlezone's POKEY couldn't either. That is a useful result: please post it. (Example build.) |
| <img src="media/verdict-match.png" width="400" alt="Example: !!! MATCH !!! PATTERN FITS THE BATTLEZONE TRAIT"> | **!!! MATCH !!! PATTERN FITS THE BATTLEZONE TRAIT** (flashing red and green, siren, explosion and a stretch of the 1812 Overture). Since the reset is the same on every working chip, every Battlezone could corrupt the score at game start. Your Atari is fine: this only matters to Battlezone. Please photograph the screen and post it! (Example build. There is also [a short video with sound](media/match-example.mp4), recorded in MAME from the MATCH example build, which says EXAMPLE BUILD on screen.) |
| <img src="media/verdict-rare.png" width="400" alt="Example: OTHER BEHAVIOUR, PLEASE POST IT!, on amber"> | **OTHER BEHAVIOUR. PLEASE POST IT!** (amber). A working POKEY isn't expected to do this after a complete reset, so it may point to a faulty chip or marginal timing in your machine. Please post it. (Example build; this one also shows the deep-scan request.) |
| <img src="media/verdict-emulator.png" width="400" alt="MAME-LIKE BEHAVIOUR, as MAME 0.285 shows it"> | **MAME-LIKE BEHAVIOUR.** RANDOM holds its value between updates, as MAME's POKEY does. That is not proof of emulation, but a real chip is not expected to do it, and the test can't see what the chip does on leaving INIT through it. Emulator authors: the code is there for you to compare. (MAME: a real result, from MAME 0.285.) |

**In Altirra?** v1.1 showed MATCH (behaviour ALTIRRA-LIKE +7) in Altirra 4.40, PAL XL/XE, because
of how Altirra models POKEY after leaving INIT. That is not hardware evidence: only real hardware counts.
v1.2 has not been run in Altirra yet; if you run it there, results are welcome. See the write-up's
[Altirra note](https://github.com/MarkHawk/battlezone-score-bug/blob/main/docs/altirra-check.md).

Every verdict screen shows:

- **RESULT CODE**, for example `B222C-23WBB-QF6B`: 14 letters and digits. They never include 0,
  O, 1 or I, so they're easy to copy. The code holds the whole verdict and a check, so a typo is
  caught. (After a deep scan the code has 16 characters and covers both scans.)
- **The key readings** (for example `94:0F 95:0F 96:1F 219:43 221:43 VAR:0`): what the chip
  returned at the moments that matter, and how many of the 241 readings varied. One photo of the
  verdict screen carries everything important.
- The behaviour line: what the program found (`OFFSET 0`, `OFFSET -2`, `ALTIRRA-LIKE +7`, another
  `OFFSET d CLOCKS`, `EDGE a/b CLOCKS`, `MAME-LIKE`, `FREE-RUNNING, NO RESET`, `OTHER START STATE n`
  or `OTHER: SEE RAW DATA`), and whether your machine is PAL or NTSC, XL/XE or 400/800.
- **TIMING CHECK** (row 6): the program checking its own timing. See below.
- **9-BIT CHECK** (row 7): a second, independent look at the chip's random-number generator,
  for information only. See below.
- The release, `V1.2`, at the bottom right.

**The two check lines.** Neither changes the verdict. The 9-bit line is information only.

- `TIMING CHECK: OK (19 REFRESH GROUPS)`. The scan's clocks fall into 19 groups, by how many
  memory-refresh cycles ANTIC steals between leaving INIT and the read. If the program's timing is
  right and your chip leaves INIT at one fixed offset, the same offset fits every group, and it does.
- `TIMING SPLIT 80 (+3): VERDICT STANDS`. One group (here the one starting at clock 80) fits
  another offset (+3) better than the result's own. That points to the program's timing in that
  group, not to your chip, and **the verdict still stands**. Please post it: it tells us where the
  timing model needs a look.
  <img src="media/verdict-split.png" width="400" alt="TEST ONLY: a simulated chip in MAME showing YOUR POKEY IS INNOCENT with TIMING SPLIT 80 (+3): VERDICT STANDS">
  *TEST ONLY: a simulated chip in MAME (offset 0, with clocks 80 to 83 moved by +3 on purpose), not
  a real chip and not MAME's own POKEY.*
- `TIMING SPLIT 226, NO FIT: VERDICT STANDS`. As SPLIT, but no offset from -16 to +16 fits more
  than half of that group's clocks.
- `TIMING CHECK: NOT POSSIBLE (NO OFFSET)`. The result has no fixed offset to check (for example
  FREE-RUNNING or OTHER START STATE). On MAME-LIKE BEHAVIOUR this row shows the line for
  emulator authors instead.
- `9-BIT CHECK: OK (00 DF EE 16 B9 SEEN)`. With POKEY's generator switched to 9 bits and RANDOM
  read once a scan line, the program saw the byte run 00 DF EE 16 B9, which the Altirra Hardware
  Reference Manual gives for exactly that (section 5.5, "9/17-bit noise generator"). The reads
  cover every position of the 9-bit sequence.
- `9-BIT CHECK: NOT SEEN (00 DF EE 16 B9)`. The run was not seen. This is **information only and
  never affects the verdict**. The pattern's only source is the Altirra manual, which does not say
  it was checked on real hardware, so NOT SEEN is not a fault in your chip or your Atari. Please
  post it anyway: real chips are how we find out what the line should say. (After a deep scan the
  same result is shown as `9-BIT: OK` or `9-BIT: NOT SEEN`.)

**What to photograph:** the whole verdict screen, as before. The two check lines are on it.

If your chip gave different values from one trial to the next near the clocks that matter
(clocks 90 to 100 or 215 to 225), or the verdict is OTHER BEHAVIOUR, the screen also says
**WOBBLES (FAULT?): START RUNS DEEP SCAN**. A working chip gives the same values every time, so
a wobble points to a faulty chip or marginal timing. Then the deep scan really helps: it shows
how often the wobble lands on each value. Otherwise the deep scan is an optional
extra.

The console keys on the verdict screen (other keys do nothing):

- **START** runs the **deep scan** (about 15 minutes): it repeats Battlezone's own three
  readings a million times and counts how often the score would have been corrupted. Press
  START again to stop it early; the results are then marked **INCOMPLETE: N OF 1,048,576
  TRIALS**, and the code says so too.
- **SELECT** shows the raw data, all 241 readings, for the curious. Press SELECT again to go back.
- **OPTION** plays the tune again.
- **RESET** starts the whole program again from the title.

### After a deep scan

<img src="media/deep-combined.png" width="400" alt="The screen after a deep scan in MAME: the verdict, the deep scan's counts, a 16-character code and PHOTOGRAPH THIS SCREEN TOO">

The verdict comes back with the deep scan's counts under it: how many of the 1,048,576 trials
gave TEMP1=$88 (the value that corrupts Battlezone's score) and the two commonest readings. It has
one 16-character code that covers both scans, and it says **PHOTOGRAPH THIS SCREEN TOO**. The
quick scan's results are kept, untouched, while the deep scan runs. SELECT then shows the raw
data, the deep scan totals and the counts **minute by minute**, so any drift as the chip warms up
shows. (MAME: this picture is from MAME 0.285, where the verdict is MAME-LIKE BEHAVIOUR.)

**If you're willing to run the deep scan,** please run it twice: once from cold (straight after
switching on), and once after the machine has been on for 30 minutes. A working chip should give
the same result cold and warm; a change points to marginal timing in that machine, and this is
the way to see it.

## How to send your result

**One photo of the verdict screen is enough; if you ran the Deep Scan, add a second photo of its
results screen.** Then, whichever is easiest for you:

- **Open a GitHub issue** with the [result form](../../issues/new?template=result.yml). It asks
  for the code, whether you ran the deep scan (cold or warm), your machine and how you loaded the
  program, and takes your photos.
- **Post in the GitHub discussion** for this project, if it's open.
- **A forum thread is coming soon**; once it's up, you can reply there with your photo instead.

Your machine model and PAL or NTSC help. The markings on the POKEY chip (a 40-pin chip, usually
C012294) help too, but **only if your case is already open**: please don't open your machine just
for this. If you run it twice (RESET runs everything again) and the code changes, please say so: a
working chip should give the same code every time, so a change points to a fault or marginal
timing.

## Hall of POKEYs

**Chips tested: 1 · Innocent: 0 · Matches: 1 · Other behaviour: 0**

| # | Who | Machine | PAL/NTSC | Verdict | Readings (clock:value) | Link |
|---|---|---|---|---|---|---|
| 1 | Avery Lee | Atari 130XE (ATR) | NTSC | MATCH, ALTIRRA-LIKE +7 (VAR:0; deep scan TEMP1 = `$88` in 524,288 of 1,048,576) | 94:`$8F` 95:`$C7` 96:`$63` 219:`$1F` 221:`$C7` | [AtariAge, comment 5938680](https://forums.atariage.com/topic/395675-can-your-atari-8-bit-help-solve-a-1980-battlezone-arcade-mystery-30-second-pokey-test/) |

Thank you to everyone who runs it.

## Is it safe?

Yes. It only reads the sound chip and draws on the screen. It writes nothing to disk, cartridge or
anything else, and changes nothing in the machine. It runs on any Atari 400, 800, XL or XE with 32K
or more, PAL or NTSC. You can't break anything by pressing keys; if you press RESET, it just
starts again. To finish, switch the computer off.

Please run it on a stock machine: CPU accelerators and 65C816 upgrades change the timing, and the
result would mean nothing.

## Prior art and new contributions

| Finding | Novelty / contribution | Evidence |
|---|---|---|
| POKEY's polynomial generators and INIT reset behaviour | 📚 Prior art / expert contribution (Avery Lee and the Altirra Hardware Reference Manual) | Established hardware model; not claimed as a new discovery |
| Battlezone's specific reset sequence and dangerous TEMP1 condition | ★ **New analysis** in the companion Battlezone investigation | Cycle-counted code and emulator experiments |
| Cycle-timed Atari 8-bit sweep, deep scan and result format | ◆ **Original diagnostic tool** designed here for this particular arcade investigation | Timing audit and emulator tests |
| +7 timing offset and TEMP1=$88 on an NTSC 130XE | ★ **New evidence for the Battlezone investigation**, measured by Avery Lee | One physical Atari home computer; not a measurement of the arcade cabinet, and not a claim that the offset was previously unknown to Altirra's author |
| Battlezone exposure at +7 | ◆ **New inference** from the cabinet schematic and measured timing | Direct arcade-board validation still open |

★ identifies a specific contribution to this investigation, not assured worldwide priority; ◆ identifies new analysis or tooling rather than a newly discovered hardware property.

## The technical bit

### What it measures

At the start of every game Battlezone writes 0 to POKEY's SKCTL register, which puts the chip into
INIT, and then 7, which releases it.
It then reads POKEY's random-number register (RANDOM) three times, 42, 96 and 219 or 221 machine
clocks after the second write, and works out a value called TEMP1 from two of the reads. The
investigation in [battlezone-score-bug](https://github.com/MarkHawk/battlezone-score-bug)
(published at the same time as this) found a race in the start-up code: if TEMP1 comes out as $88,
a stray write can land in the top byte of the score. Whether a real chip ever returns those values
depends on exactly what its random-number generator does on the clocks just after leaving INIT.
Emulators don't reproduce that, and we have not found it measured in the sources we checked.
Avery Lee, the author of Altirra, has explained that INIT clears the generators one bit per
cycle, so 17 cycles reset them fully, and Battlezone holds INIT for 56. So every working chip
gives the same sequence after the reset, every time it is switched on; what is not known is the
exact clock offset. One good result from a real Atari therefore settles it for the design.

On an Atari computer POKEY runs from the same clock as the 6502, so the program can repeat
Battlezone's SKCTL sequence exactly. The **sweep** reads RANDOM 64 times at every clock from 20 to
260 after leaving INIT: 15,424 trials. After leaving INIT, POKEY's 17-bit generator runs a fixed sequence,
so lining the readings up with that sequence shows how this chip behaves.

### How the verdict is decided

The rules are the same in the program and in `tools/pokeymodel.py`:

1. **Fit**: the offset d (−16 to +16 clocks) at which the most clocks match the generator's
   sequence from its state on leaving INIT. If at least 229 of 241 match (95%), the chip starts the
   generator from that state on leaving INIT, d clocks early or late: `OFFSET 0`, or `OFFSET d CLOCKS` (shown as `OFFSET -2` and
   `ALTIRRA-LIKE +7` for those two offsets). If some readings
   also take the value from one clock later or earlier, it is `EDGE a/b CLOCKS`.
2. Otherwise, if there are 40 or fewer distinct values in 241 clocks: `MAME-LIKE` (RANDOM held
   between updates). A real
   chip gives a new value on almost every clock: over 100 distinct values in this range at any
   alignment.
3. Otherwise, if 121 or more clocks vary between trials: `FREE-RUNNING, NO RESET` (leaving INIT
   does not restart the generator).
4. Otherwise a search of all 131,071 start states: `OTHER START STATE n`, or `OTHER: SEE RAW DATA`.

After a complete reset a working chip should fit one fixed offset. `EDGE`, `FREE-RUNNING` and
`OTHER START STATE` are not expected from it; they are kept to catch a faulty chip or marginal
timing in a particular machine.

**Danger** comes from the sweep's own values at clock 96 (the angle read) and clock 221 (the
halving read). TEMP1 is $88 when the angle read's low four bits are 3 and the halving read's bit 0
is 1, with the game's timer bit 6 set (half of all starts). On those starts Battlezone always reads
the halving bit at clock 221: it reads at 219 only when bit 6 is clear, where $88 cannot occur.
That comes from counting the cycles in the game's code (the same in all three ROM sets) and agrees
with all 714 `bzone`/`bzonea` game starts logged in MAME; the evidence is in
[docs/DANGER-RULE.md](docs/DANGER-RULE.md). (v1.0 to v1.1.1 also counted the read at 219; on every
saved sweep, including MAME's, the verdict is the same either way.) If any combination of the main
and alternative values seen at 96 and 221 gives $88, the chip is a **MATCH**. Otherwise, an exact or fixed-offset fit is
**INNOCENT**, `MAME-LIKE` is **MAME-LIKE BEHAVIOUR**, and anything else is **OTHER BEHAVIOUR**. Of
the fixed offsets the fit tries (−16 to +16), −14, −2 and +7 give TEMP1=$88 in the model; +7 is
what Altirra showed for v1.1. The deep scan still reads at 219 on half its trials and at 221 on the
other half, but counts TEMP1=$88 on the 221 trials only.

### The result code

The quick code has fourteen characters from `23456789ABCDEFGHJKLMNPQRSTUVWXYZ`, holding 70 bits:
a version (2 bits, 3 from v1.2), the class (3), its parameter (17: the offset, edge or start
state, or the number of distinct values), PAL (1), XL/XE (1), danger (2), varied clocks (8), the
best fit (8), sweep code V (12: the low 12 bits of a CRC-16/CCITT of the 241 main values), the
timing check (2: 0 not possible, 1 OK, 2 SPLIT), the 9-bit check (2: 1 OK, 2 NOT SEEN) and a 12-bit
check (CRC-16/CCITT of the rest).

After a deep scan the code has sixteen characters, 80 bits: version 3, the same class, parameter,
PAL, XL/XE, danger, sweep code V (12) and the two checks, then whether the deep scan was complete
(1), the trials run in 1,024s if it was stopped early (10), the number of TEMP1=$88 trials (15:
exact up to 16,383, then in steps of 128; 221 trials only) and the 12-bit check.

Codes from v1.0 to v1.1.1 have version 1 (14 characters) or 2 (16 characters), with the full
16-bit sweep code V and no check fields, and their danger value and TEMP1=$88 count also used the
halving read at 219. They are the same length, and the decoder tells them apart by the version and
still decodes them. The sweep always runs to the end, so an incomplete
result can only come from a deep scan stopped with START, and the decoder says so. To decode a
code:

```
python3 tools/pokeymodel.py --code B222C-23WBB-QF6B
python3 tools/pokeymodel.py --sweep sweep.txt NTSC XL    # the code a sweep file should give
python3 tools/pokeymodel.py --sweep sweep.txt NTSC XL 9NOTSEEN   # the same, if the 9-bit line said NOT SEEN
python3 tools/pokeymodel.py --sweep sweep.txt NTSC XL bz.txt     # and the combined code after a deep scan
```

(`sweep.txt` and `bz.txt` are the files `tools/mame_check.sh` saves.)

### Timing

- Each trial starts with `INC WSYNC` twice, so it always starts on the same cycle of a scan line.
  It then writes SKCTL = 0, waits 56 clocks (Battlezone's gap between its two SKCTL writes),
  writes SKCTL = 7 and reads RANDOM after a delay taken from a table. "Clock k" counts from the
  write cycle of `STA SKCTL` (#7) to the read cycle of `LDA RANDOM`.
- During the scan only two status lines are displayed, and interrupts and sound are off. Trials
  run on the scan lines below the status lines, where the only DMA is ANTIC's memory refresh
  (cycles 25, 29, ..., 57 of every line). The delay tables allow for those stolen cycles.
  [docs/TIMING.md](docs/TIMING.md) checks every delay against the assembled program bytes.
- The analysis doesn't depend on perfect timing: aligning with the generator's sequence shows
  which clock each read really latched.
- The deep scan has its own memory: the sweep's 241 readings, the varied clocks and the
  classification are not touched while it runs (the MAME check compares them byte for byte).
  Its minutes are counted in video frames (3,595 a minute on NTSC, 2,992 on PAL).
- RESET sends the Atari through its usual warm start, and the program has set the warm-start
  vector (DOSINI) to its own beginning, so it reappears at the title instead of in BASIC or
  the self-test. The warm start clears the OS screen, which on a 32K machine is the top 1K of
  memory ($7C20 up), so only buffers the program rebuilds live there; the character set loads
  at $7000.
- **Timing check.** The groups come from the same cycle model as the delay tables
  (`tools/timing.py gen` writes them), and `tools/timing.py check` compares each clock's group
  with the refresh cycles counted in the assembled code. On the Atari, the program finds the best
  offset in each group and compares it with the result's.
- **9-bit check.** After the sweep, with display DMA off, the program sets AUDCTL bit 7 and reads
  RANDOM once a scan line (`STA WSYNC`, `LDA RANDOM`), 224 lines a frame from line 8, for 12
  frames, looking for 00 DF EE 16 B9. The 9-bit generator repeats every 511 clocks and a line is
  114 clocks (prime to 511), so reads a line apart step through every position.
  `tools/timing.py check` proves from the assembled bytes that the read falls on the same cycle
  of every line, that the slowest path of the loop still meets the next WSYNC (cycle 60 of 103,
  counting all nine refresh cycles), that the reads stay on lines 8 to 234, clear of vertical
  blank, and that 12 frames cover every position on NTSC (9 needed) and PAL (3 needed).
- The title, graphics and music only run when no trial is running. Before each scan the program
  switches interrupts off and puts POKEY back as the scan needs it (AUDCTL = 0, all channels
  silent). The music sets SKCTL = 3 and AUDCTL = $50 itself.

### In emulators

In MAME 0.285 (NTSC 800XL) the program reports **MAME-LIKE BEHAVIOUR**. The sweep holds a few values
over long runs of clocks ($FF up to clock 53, then $07, $0F, $1F, ...): 11 distinct values in 241
clocks, each the generator's value at some earlier clock, and 177 clocks varied between trials (the
exact numbers, and so the code, change a little from run to run in MAME). MAME
works out RANDOM only when it brings POKEY up to date, not on every clock, so a read returns the
value from the last update. That is fine for games, but not for this test. The same lag made MAME's
Battlezone read $FF, $FF, $EC at game start, which is why the question can't be settled in an
emulator. In the deep scan MAME's commonest triples were `FF 3F 0C` and `FF 1F 86` (TEMP1 $8D,
460,777 and 460,597 of 1,048,576 trials), never $88, and the counts held steady minute by minute. The full data from the v1.0 release check is in `docs/mame-a800xl-*.txt`, with the raw data
and deep scan pages in `media/`. The v1.1.1 rerun gave the same verdict and the same two codes (the
counts differ a little, as MAME's do from run to run); its log is in `docs/mame-v1.1.1-check.txt`,
and `media/deep-combined.png` is from that run. On PAL (`a800xlp`, data in `docs/mame-a800xlp-*.txt`)
MAME also shows MAME-LIKE BEHAVIOUR (10 distinct values, 207 clocks varied), and its deep scan
counted 103 TEMP1=$88 trials in 1,048,576, from two rare triples (`FF C3 19` and `FF 83 19` at
clock 221). That comes from MAME's held values, not from any chip.

**v1.2 in MAME 0.285.** MAME-LIKE BEHAVIOUR on the NTSC and PAL 800XL and the 800 (48K), with
9-BIT CHECK: OK; the deep scans on NTSC and PAL counted TEMP1=$88 in 0 of 1,048,576 trials. The
screenshots in `media/` are from this run, and the full log is `docs/mame-v1.2-check.txt`.

**The 9-bit check in MAME (v1.2 development).** A first version of the check read across frame
boundaries. In MAME 0.285 it failed on the NTSC 800XL and passed on the PAL 800XL and the 800.
Logging the reads showed why: MAME's ANTIC does not release a CPU waiting on WSYNC during vertical
blank (scan lines 248 onwards) until the next frame starts, so reads 15 lines (NTSC) or 65 lines
(PAL) apart were missing, and on the NTSC 800XL the missing positions included the pattern's.
Every read was what MAME's 9-bit generator held at that moment, so this was not MAME's lagged
RANDOM. The manual says WSYNC works in vertical blank on the real machine, but the released check
does not rely on it: it reads only on lines 8 to 234 of each frame. With that, MAME 0.285 shows
**9-BIT CHECK: OK** on the NTSC and PAL 800XL and the 800. MAME's timing check is NOT POSSIBLE,
because MAME-LIKE has no fixed offset.

**Altirra** emulates POKEY clock by clock, and its manual says the generator "begins counting
immediately" when SKCTL leaves INIT. So in Altirra we expected a steady sweep that fits
the sequence from INIT at one fixed offset. In Altirra 4.40 (PAL XL/XE) v1.1 showed **MATCH**, behaviour
`ALTIRRA-LIKE +7`, with 0 of 241 clocks varied: offset +7 is one that gives TEMP1=$88. That is how
Altirra models POKEY after leaving INIT, not hardware evidence. v1.2 measures the same way but has not
been run in Altirra; results from it are welcome. Emulators, even very good ones, are not
hardware: only a real chip settles it. See the write-up's
[Altirra note](https://github.com/MarkHawk/battlezone-score-bug/blob/main/docs/altirra-check.md).

### The look and the music

Everything on screen is original: a thin-stroke character set made for this program
(`tools/mkfont.py`), a wireframe tank of our own design, hills and a radar
(`tools/mkmodel.py`), all drawn as lines in a 64-line hi-res band, double-buffered. The verdict
screens use ANTIC modes 7 and 6 for the headlines and mode 2 for the text, with display list
interrupts to set each row's colour. Atari hi-res modes take their colour from the background, so
the background is the darkest shade of each screen's colour (near-black green, amber or red) rather
than pure black.

Music: Tchaikovsky, *1812 Overture* (1880). It's a chiptune arrangement for POKEY, written for this
program (`tools/mktune.py`), of the coda where the cannons fire. Over the cannons the orchestra
plays the first eight bars of Lvov's anthem "God Save the Tsar" (1833) in E flat; here it is played
low, two octaves below the written melody and doubled an octave higher, with the 11 cannon shots on
the beats where they fall in a reference recording, then an E flat chord with bells, and on a
MATCH a deep explosion to finish (18.9 s in all); the other verdicts play the first two bars and the
chord. The lead is a 16-bit pure tone with an envelope and
vibrato, the second voice doubles it, the bass plays the root, and the cannons and the explosion are
noise bursts. It runs from the vertical blank interrupt in
1/50 s ticks; NTSC machines skip every sixth frame, so it plays at the same speed on PAL and NTSC.
In MAME the MATCH tune lasts 18.8 s on NTSC and on PAL (18.9 s in the score, the explosion's
last moments being silent), and all 22 of its lead notes were checked for pitch in the recordings
on both.

### Building it yourself

You need cc65 (ca65 and ld65, version 2.18 or later) and Python 3.

```
./build.sh                       # or CC65_BIN=/path/to/cc65/bin ./build.sh
FORCE=1 ./build.sh               # an example build (0 INNOCENT, 1 MATCH, 2 OTHER BEHAVIOUR, 3 MAME-LIKE)
```

This regenerates the character set, the wireframe tables, the music and the delay tables. It then
assembles `dist/pokeyreset.xex` and `dist/pokeyreset.atr`, checks the timing of the assembled code
and rewrites `docs/TIMING.md`. `tools/mame_check.sh a800xl OUT` runs the program in MAME, presses
the console keys and saves every screen and the data. You need your own copy of the Atari BIOS
files for MAME; none are included here.

### Files

| Path | What it is |
|---|---|
| `dist/pokeyreset.xex`, `dist/pokeyreset.atr` | the program, ready to run |
| `src/pokeyreset.s` | the measurement and analysis, and the start-up |
| `src/ui.s`, `src/gfx.s`, `src/sound.s` | screens, result code, graphics, music player |
| `tools/timing.py` | cycle model: makes the delay tables and checks the assembled code |
| `tools/mkfont.py`, `tools/mkmodel.py`, `tools/mktune.py` | character set, wireframes, music |
| `tools/pokeymodel.py` | the POKEY model, sweep analysis and result-code decoder (copy from the investigation) |
| `tools/mame_check.sh`, `tools/mame_check.lua`, `tools/mng2mp4.py` | the MAME runs and the video |
| `tools/mkatr.py` | builds the bootable disk image |
| `docs/TIMING.md` | timing proof, generated |
| `docs/DANGER-RULE.md` | why danger uses the halving read at clock 221 only |
| `docs/mame-v1.2-check.txt` | the MAME regression log for v1.2 |
| `docs/forum-post.md` | draft of the forum post |
| `.github/ISSUE_TEMPLATE/result.yml` | the result form |

## Credits and licence

Built by Mark Hawkings with Claude's help (Anthropic's AI assistant), which wrote most of the code
and text. Timing facts come from the
[Altirra Hardware Reference Manual](https://www.virtualdub.org/downloads/Altirra%20Hardware%20Reference%20Manual.pdf)
by Avery Lee, as is the 9-bit check's pattern, 00 DF EE 16 B9 (section 5.5, "9/17-bit noise
generator", 2026-01-02 edition). Music: Tchaikovsky, 1812 Overture (1880), chiptune arrangement for POKEY written for
this program. All code, graphics and the character set are original. Nothing from the Battlezone
ROMs or the Atari operating system is included. The write-up of the bug is in
[battlezone-score-bug](https://github.com/MarkHawk/battlezone-score-bug). MIT licence: see
[LICENSE](LICENSE).

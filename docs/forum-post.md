# Forum post draft (AtariAge, Atari 8-bit forum)

Draft only: link to the repository or the release, no attachments.

---

**Title:** Can your POKEY help solve a Battlezone arcade bug? A 7-minute test for any 400/800/XL/XE

Arcade Battlezone (1980) sometimes shows a score in the millions that nobody earned. An
investigation of the game code found a start-up race that can corrupt the top byte of the
score. It can happen only if POKEY returns particular values from RANDOM in the few hundred
cycles after the game resets it (SKCTL = 0, then 7). Emulators don't model that exactly, and
I haven't found it measured in the sources I checked.

Your 8-bit has the same POKEY, clocked 1:1 with the CPU, so it can answer the question. I've
written a small test program: it repeats the game's reset thousands of times, reads RANDOM at
every clock from 20 to 260 cycles afterwards, then repeats the game's own three reads a
million times. It prints which behaviour your chip shows and whether it would trigger the bug.

Download (ATR and XEX, source included): https://github.com/MarkHawk/pokey-reset-test/releases

It boots from the ATR (SIO2SD, SDrive-MAX, FujiNet, RespeQt and so on) or loads as an XEX,
needs 16 KB and no DOS, and takes about 7 minutes. Please use a stock machine (no accelerator).

If you run it, please post:
- a photo of the results screen, and of the raw data screen (press SELECT);
- your machine model and PAL or NTSC;
- the POKEY markings if you can see them without opening the case.

The program and this post were made with the help of Claude (Anthropic's AI assistant). The
README explains how it works, and the timing is checked from the assembled code. Thanks!

# Forum post draft (AtariAge, Atari 8-bit forum)

Draft only: link to the GitHub release, no attachments.

---

**Title:** Can your Atari 8-bit help solve a 1980 Battlezone arcade mystery? (30-second POKEY test)

In 1980, Battlezone arcade cabinets now and then showed impossible scores in the millions. Atari's
programmers said they could never recreate it in testing. Going through the game's code, I found a
race at game start that can write a stray value into the top of the score, but only if the POKEY
chip returns particular random numbers just after the game resets it. Emulators don't model that,
and I have not found it measured in the sources I checked.

Your 400, 800, XL or XE has the same POKEY, running in step with the CPU, so it can answer the
question. **The Battlezone Bug Hunt** repeats the game's reset thousands of times, reads the chip
clock by clock, and shows a verdict in about 30 seconds: INNOCENT, OTHER BEHAVIOUR, MAME-LIKE BEHAVIOUR, or
MATCH (siren, explosion and a burst of the 1812 Overture). Every result helps, including "innocent".
Needs 32K; PAL or NTSC; writes nothing.

In Altirra the previous version showed MATCH, which is not hardware evidence; only a real Atari
counts. (v1.2 hasn't been run in Altirra yet: results from it are welcome too.)

Download v1.2 (XEX and ATR, with source): https://github.com/MarkHawk/pokey-reset-test/releases/tag/v1.2

To reply, just post a photo of the verdict screen (it shows the result code and your machine),
plus your machine model. If you ran the optional Deep Scan, add a photo of its results screen too.
There's also a GitHub issue form.

Full disclosure: I built it with Claude's help (Anthropic's AI assistant). It has been tested in
MAME, but not yet on a real machine. Yours could be the first!

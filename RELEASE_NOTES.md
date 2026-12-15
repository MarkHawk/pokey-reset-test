# v1.1.1

POKEY reset test v1.1.1 for the 1980 Battlezone arcade score investigation. A small update to
v1.1: the measurement, the timing, the deep scan, the result code, the graphics and the music are
unchanged. Only real hardware counts.

## Release files

| File | What it is | SHA-256 |
|---|---|---|
| `pokeyreset.xex` | program file for SD loaders, flash carts and DOS | `0945142e0d43419a297ba0593f360eba9788716d6f438fede974e24ee60d9863` |
| `pokeyreset.atr` | bootable single-density disk image, no DOS | `330038fde3954b7d463f5fc2d20c7e4f2ed1b880495571be4040db007409424a` |

## What changed since v1.1

- The verdict screen and the deep-scan screen show **V1.1.1** at the bottom right, so a photo of
  any result shows which release made it. The title says V1.1.1 too. Every existing line is kept.
- README: the verdict and behaviour names now match what the program prints (OTHER BEHAVIOUR,
  MAME-LIKE, OFFSET 0, OFFSET -2, ALTIRRA-LIKE +7, OTHER: SEE RAW DATA). It notes that Altirra
  shows MATCH, which is not hardware evidence, and corrects which fixed offsets are dangerous
  (in the model: -14, -2 and +7 of the -16 to +16 the fit tries). New screenshots.
- MAME regression logs for this release in `docs/`.

## What was tested

- `sh build.sh`: 241 of 241 sweep clocks on target, both Battlezone modes ok (42, 96, 219 and
  42, 96, 221); `docs/TIMING.md` is unchanged from v1.1. Two builds give the same SHA-256s.
- Example builds `FORCE=0` to `3`: 241 of 241 on target each; in MAME each shows its verdict
  (INNOCENT, MATCH, OTHER BEHAVIOUR with the deep-scan request, MAME-LIKE) with V1.1.1.
- MAME 0.285, `a800xl` (NTSC): MAME-LIKE BEHAVIOUR, code D224U-D455C-FW9D, the same as v1.0.
  Keys during the sweep changed nothing (241 of 241 clocks, 9.8 s). SELECT and OPTION did not stop
  the deep scan; all 1,048,576 trials ran, TEMP1=$88 in 0, combined code M224-U8NV-ZZW2-25NY (the
  same as v1.0). The sweep data was byte for byte the same after the deep scan (1,229 bytes).
  `pokeymodel.py --sweep` on the saved sweep gives the on-screen code, and `--code` decodes both.
- MAME 0.285, `a800xlp` (PAL): PAL detected, MAME-LIKE BEHAVIOUR, code D224Q-EY53B-QG76; the same
  checks passed. Deep scan complete, combined code M224-Q4ME-ZZW2-EYEE, TEMP1=$88 in 103 trials, from
  two rare MAME triples (`FF C3 19` and `FF 83 19` at clock 221). That comes from MAME's held RANDOM
  values, not from a chip.
- MAME, START during the deep scan at 200,009 trials: INCOMPLETE, and `--code` reports it so.
- MAME, RESET on the verdict screen, the title, during the scan, on the raw data page and during
  the deep scan: back to the title each time and a fresh verdict after, on `a800xl`, `a600xl` with
  32K and `a800` with 48K.
- MAME, `a400` with 16K: "POKEYRESET NEEDS 32K OF MEMORY OR MORE", and it stops.
- Altirra 4.40, PAL XL/XE, by the project owner, on v1.1 (the same measurement code): MATCH,
  ALTIRRA-LIKE +7, 0 of 241 clocks varied. This is how Altirra models POKEY after a reset, not
  hardware evidence. v1.1.1 has not been run in Altirra.
- Not yet run on a real machine. That is what this release is for.

## Still outstanding (planned for v1.2)

- A runtime self-check of the refresh-group timing on the machine itself (today it is checked
  only by `tools/timing.py` against the cycle model).
- The 9-bit RANDOM check (`00 DF EE 16 B9`).

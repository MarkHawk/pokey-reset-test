# The danger rule (v1.2): halving read at clock 221 only

From v1.2 the program judges danger from the angle read at clock 96 and the halving read at
clock 221. v1.0 to v1.1.1 also used the halving read at clock 219. Only the rule changed: the
sweep, its timing and the Battlezone reads at 42, 96 and 219/221 are exactly as before, and the
deep scan still runs half its trials with the third read at 219 and half at 221.

## Why

**From the game code.** In ROBCHK the angle read is `LDA $182A` at `$6A47` (clock 96) and the
halving read is `LDA $182A` at `$6A7D`. Between them:

- `BIT $3A` / `BVS $6A52` skips `EOR #$FF` when INTCT bit 6 is set (one cycle shorter);
- the sine routine (`JSR $5E4B`) takes `EOR #$7F` / `ADC #0` (three more cycles) when the angle
  plus $40 is $41 or more.

Counting cycles from read to read:

| Start | Cycles | Halving read at |
|---|---|---|
| INTCT bit 6 clear | 123 | clock 219 |
| INTCT bit 6 set, angle nibble 1 to 15 | 125 | clock 221 |
| INTCT bit 6 set, angle nibble 0 | 122 | clock 218 |

TEMP1=$88 needs INTCT bit 6 set and an angle nibble of 3 (the write-up, REPORT section 12.4),
so on every start that can give $88 the game reads the halving bit at 221. The read at 219
happens only with bit 6 clear, where $88 cannot occur.

**All three ROM sets.** `bzonea` is byte for byte the same as `bzone` here. In `bzonec` the
same code sits at `$646A` to `$64A0`; it differs only in the subroutine address (`JSR $584A`)
and one zero-page operand (`BIT $BC`), and its sine routine has the same instructions, so the
cycle counts are the same.

**In MAME 0.285.** The investigation's logged game starts (fault-injected read values, MAME's
own CPU timing), 714 starts of `bzone` and `bzonea`, with the angle the game used:

| Start | Reads (clocks after SKCTL=7) | Starts |
|---|---|---|
| INTCT bit 6 clear | 42, 96, 219 | 118 |
| INTCT bit 6 set, angle nibble 1 to 15 | 42, 96, 221 | 588 |
| INTCT bit 6 set, angle nibble 0 | 42, 96, 218 | 8 |

No exception. In the same logs `bzonec` (472 starts, all with bit 6 set) reads at 43, 97 and
222: one clock later throughout, with the same gaps (54 and 125 clocks) as `bzone`. The
program measures `bzone` and `bzonea` timing, as before. (The write-up finds that `bzonec`
cannot carry TEMP1=$88 into the score: it rewrites the byte.)

## What it changes

Checked on every sweep saved during v1.2 development (57 sweeps in MAME 0.285, including
every simulated-chip run, and the v1.0 and v1.1.1 MAME sweeps in `docs/`): no verdict and no
danger value changes. Of the fixed offsets the fit tries (-16 to +16), -14, -2 and +7 are
dangerous under both rules: all three give $88 with the 221 read (angle $C3, $B3, $63; halving
$91, $A3, $C7).

- **Verdict.** A chip whose only odd halving value is at 219 is no longer MATCH or SOMETIMES
  DANGEROUS. No fixed offset does that, and no saved MAME sweep does. In MAME a simulated chip
  (TEST ONLY) at +7 with clock 221 alone moved shows the difference: see
  `docs/mame-v1.2-check.txt`.
- **Deep scan.** The TEMP1=$88 count covers the 221 trials only (about half of the 1,048,576),
  and on the totals page `<<<` marks only 221 rows. A 219 row still shows its TEMP1 value. MAME's
  saved deep scans count the same under both rules: 0 on the NTSC 800XL, and 103 on the PAL
  800XL (v1.1.1), whose $88 triples were all at 221.
- **Raw data page.** The angle and both halving values are shown as before; the NOT DANGEROUS
  line gives TEMP1 for the 221 read only.
- **Result codes.** Version 3 codes (v1.2) carry the 221-only danger value; versions 1 and 2
  (v1.0 to v1.1.1) used 219 and 221. `tools/pokeymodel.py --code` says which.

The same rule is in `src/pokeyreset.s` (`analyse`, `is88`), `src/ui.s` (`count88` and the
per-minute table) and `tools/pokeymodel.py` (`danger_field`, `deep_n88`).

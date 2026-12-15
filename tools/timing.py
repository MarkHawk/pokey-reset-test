#!/usr/bin/env python3
"""timing.py: cycle model, delay-table generator and listing check for pokeyreset.

  timing.py gen  OUT.inc            write the delay tables and the TEMP1 table for ca65
  timing.py check BIN LABELS [MD]   run the assembled trial routines, byte by byte, through the
                                    cycle model and check every SKCTL write and RANDOM read lands
                                    on its target clock; optionally write the proof to MD

Machine model (Altirra Hardware Reference Manual, sections 4.9 WSYNC and "Memory refresh DMA"):
- a scan line is 114 machine cycles; CPU and POKEY run from the same clock;
- with no playfield, player/missile or display-list DMA on the line, ANTIC steals only the nine
  memory-refresh cycles, at horizontal cycles 25, 29, ..., 57, on every line;
- each trial starts with INC WSYNC twice. A read-modify-write instruction writes WSYNC on two
  consecutive cycles and the 6502 cannot be halted on a write, so (section 4.9) "an INC WSYNC
  instruction has the useful behavior of ignoring whether the next cycle is occupied by DMA, with
  the next instruction starting on cycle 105": the first cycle of the instruction after it is on
  cycle 105, whatever the line. The exception is an INC whose two writes fall on cycles 103 and
  104 (the next instruction's second cycle then slips a whole line); the first INC can land there,
  but the second always starts on cycle 105, writes on cycles 109-110 and is never the exception;
- a 6502 read cycle that falls on a stolen cycle is repeated on the next free cycle; a write
  cycle cannot be held, so the tables are chosen so that no SKCTL write meets a refresh cycle.

Clock convention (the same as tools/pokeymodel.py and the Battlezone measurements): "clock k"
means the RANDOM read cycle comes k machine cycles after the write cycle of STA SKCTL (#7).
On Battlezone, $567B STA $182F to $69E8 LDA $182A is 42 clocks; the reset gap from $5654 STA
$182F (#0) to $567B is 56 clocks (straight-line code: 3+4+4+13x3+2+4).
"""
import math, re, sys

LINE = 114
STEALS = frozenset(range(25, 58, 4))          # refresh DMA cycles on each line
RESUME = 105                                  # first cycle of the instruction after INC WSYNC
GAP = 56                                      # SKCTL=0 write to SKCTL=7 write, Battlezone
SWEEP = range(20, 261)                        # clocks swept
BZ_READS = {219: (42, 96, 219), 221: (42, 96, 221)}
MAXBACK = 255                                 # sled entry offset from the CMP zp tail

# ---------------------------------------------------------------- cycle simulation
def run(cycles):
    """cycles: list of (kind, tag) with kind 'R' or 'W'; the first is the cycle on RESUME.
    Returns {tag: clock} for tagged cycles, or None if a write meets a refresh cycle."""
    t = RESUME
    out = {}
    first = True
    for kind, tag in cycles:
        if not first:
            t += 1
        first = False
        while t % LINE in STEALS:
            if kind == 'W':
                return None
            t += 1
        if tag:
            out[tag] = t
    out['_end'] = t
    return out

def sled(d):            # a delay of d cycles (d >= 3): CMP #imm pairs ending in CMP zp, all reads
    return [('R', None)] * d

def jmp_tail():         # the JMP after INC WSYNC, all three cycles from cycle 105
    return [('R', None)] * 3

JMP = [('R', None)] * 3
LDA_IMM = [('R', None)] * 2
def sta(tag): return [('R', None)] * 3 + [('W', tag)]
def ld_abs(tag): return [('R', None)] * 3 + [('R', tag)]

def sweep_cycles(dp, dg, dk):
    return (jmp_tail() + sled(dp) + LDA_IMM + sta('w0') + JMP + sled(dg) + LDA_IMM + sta('w7')
            + JMP + sled(dk) + ld_abs('r'))

def bz_cycles(dp, dg, d1, d2, d3):
    return (jmp_tail() + sled(dp) + LDA_IMM + sta('w0') + JMP + sled(dg) + LDA_IMM + sta('w7')
            + JMP + sled(d1) + ld_abs('r1') + JMP + sled(d2) + ld_abs('r2') + JMP + sled(d3) + ld_abs('r3'))

def fit(make, fixed, target_tag, base_tag, want, lo=3, hi=MAXBACK + 3):
    """Smallest delay d in [lo, hi] such that clock(target) - clock(base) == want."""
    for d in range(lo, hi + 1):
        r = run(make(*fixed, d))
        if r is None or target_tag not in r:
            continue
        diff = r[target_tag] - r[base_tag]
        if diff == want:
            return d, r
        if diff > want:
            return None, None
    return None, None

def solve_sweep(k):
    for dp in range(3, 3 + LINE):
        # reset gap
        dg = None
        for g in range(3, 3 + 80):
            r = run(sweep_cycles(dp, g, 3))
            if r is None or 'w7' not in r:
                continue
            if r['w7'] - r['w0'] == GAP:
                dg = g; break
            if r['w7'] - r['w0'] > GAP:
                break
        if dg is None:
            continue
        for dk in range(3, MAXBACK + 4):
            r = run(sweep_cycles(dp, dg, dk))
            if r is None:
                break
            if r['r'] - r['w7'] == k:
                return dp, dg, dk, r
            if r['r'] - r['w7'] > k:
                break
    raise SystemExit(f'no timing for clock {k}')

def solve_bz(c3):
    want = BZ_READS[c3]
    for dp in range(3, 3 + LINE):
        dg = None
        for g in range(3, 3 + 80):
            r = run(bz_cycles(dp, g, 3, 3, 3))
            if r and r['w7'] - r['w0'] == GAP:
                dg = g; break
            if r and r['w7'] - r['w0'] > GAP:
                break
        if dg is None:
            continue
        ds = []
        ok = True
        for i, tag in enumerate(('r1', 'r2', 'r3')):
            found = None
            for d in range(3, MAXBACK + 4):
                args = ds + [d] + [3] * (2 - i)
                r = run(bz_cycles(dp, dg, *args))
                if r is None:
                    break
                if r[tag] - r['w7'] == want[i]:
                    found = d; break
                if r[tag] - r['w7'] > want[i]:
                    break
            if found is None:
                ok = False; break
            ds.append(found)
        if ok:
            return (dp, dg, *ds), run(bz_cycles(dp, dg, *ds))
    raise SystemExit(f'no timing for Battlezone reads ending {c3}')

def refresh_steals(w, r):
    """Refresh cycles strictly between the write cycle w and the read cycle r."""
    return sum(1 for t in range(w + 1, r) if t % LINE in STEALS)

def group_runs(groups):
    """[(group, run length), ...] for the sweep's per-clock groups; every group in one run, in
    order 0, 1, 2, ... (the run-length table on the Atari assumes this)."""
    runs = []
    for g in groups:
        if runs and runs[-1][0] == g:
            runs[-1][1] += 1
        else:
            runs.append([g, 1])
    assert [g for g, _ in runs] == list(range(len(runs))), f'refresh groups not in runs: {runs}'
    return [tuple(x) for x in runs]

def sweep_groups():
    """Refresh group of each sweep clock, from the cycle model (as gen writes it)."""
    return [refresh_steals(x[3]['w7'], x[3]['r']) for x in (solve_sweep(k) for k in SWEEP)]

# ---------------------------------------------------------------- TEMP1 (ROBCHK), from the sine function
def sin16(a):
    """16-bit sine of a 256-step angle, floor(32768 sin), quarter-wave mirrored, top clamped.
    For angles 0-16 (all ROBCHK uses at game start) this equals the game's own table."""
    a &= 0xFF
    def q(a):
        if a >= 0x41:
            a = (a ^ 0x7F) + 1
        return min(0x7FFF, math.floor(32768 * math.sin(2 * math.pi * a / 256)))
    return q(a) if a < 0x80 else (-q(a & 0x7F)) & 0xFFFF

def asr16(v): return ((v >> 1) | (v & 0x8000)) & 0xFFFF

def temp1_of(v6, angle_read, halving_read):
    """TEMP1 after ROBCHK: 3/4 of the sine of +-(angle_read & 15), halved if halving_read bit 0."""
    ang = (angle_read & 0x0F) if v6 else (~(angle_read & 0x0F)) & 0xFF
    s = sin16(ang)
    v = (s - asr16(asr16(s))) & 0xFFFF
    if halving_read & 1:
        v = asr16(v)
    return v & 0xFF

# ---------------------------------------------------------------- gen
def gen(path):
    lines = ['; generated by tools/timing.py gen: do not edit', '', '        .segment "RODATA"']
    sw = [solve_sweep(k) for k in SWEEP]
    for name, idx in (('sw_back_p', 0), ('sw_back_g', 1), ('sw_back_k', 2)):
        vals = [s[idx] - 3 for s in sw]
        assert max(vals) <= MAXBACK
        lines.append(f'{name}:')
        for i in range(0, len(vals), 16):
            lines.append('        .byte ' + ','.join(f'{v}' for v in vals[i:i + 16]))
    # refresh groups (method from branch v1.1-preview, 8a7e85c): each clock's group is the number
    # of refresh cycles between the SKCTL=7 write and the read. Written as run lengths to save
    # space, so every group must be one run of clocks; check() compares them with the trace.
    groups = [refresh_steals(x[3]['w7'], x[3]['r']) for x in sw]
    runs = group_runs(groups)
    lines.append(f'NGRP = {len(runs)}')
    lines.append('grp_len: .byte ' + ','.join(str(n) for _, n in runs) + ',0')
    lines.append(f'SW_FIRST = {SWEEP.start}')
    lines.append(f'SW_COUNT = {len(SWEEP)}')
    for c3 in (219, 221):
        d, _ = solve_bz(c3)
        lines.append(f'bz_back_{c3}: .byte ' + ','.join(str(x - 3) for x in d))
    lines.append('; TEMP1 with INTCT bit 6 set, index = (halving bit 0) * 16 + (angle read & 15)')
    t = [temp1_of(1, a, h) for h in (0, 1) for a in range(16)]
    lines.append('temp1_tab: .byte ' + ','.join(f'${v:02X}' for v in t))
    need = {
        'SLED_P': max(s[0] for s in sw) - 3, 'SLED_G': max(s[1] for s in sw) - 3,
        'SLED_K': max(s[2] for s in sw) - 3,
    }
    bz = [solve_bz(c)[0] for c in (219, 221)]
    for i, n in enumerate(('BZSLED_P', 'BZSLED_G', 'BZSLED_1', 'BZSLED_2', 'BZSLED_3')):
        need[n] = max(b[i] for b in bz) - 3
    for n, v in need.items():
        lines.append(f'{n} = {v}')
    open(path, 'w').write('\n'.join(lines) + '\n')
    print(f'wrote {path}: {len(sw)} sweep clocks, Battlezone sets 219/221, sled sizes ' +
          ', '.join(f'{k} {v}' for k, v in need.items()))

# ---------------------------------------------------------------- the 9-bit check's read loop
# Altirra Hardware Reference Manual (2026-01-02): 4.9, a write to WSYNC up to cycle 103 waits for
# the start of horizontal blank on the same line and the next instruction resumes at cycle 105
# (its first cycle may run at 104); 4.14, nine refresh cycles on every line, from cycle 25 every
# 4 cycles, also in vertical blank. VCOUNT is the scan line / 2.
NINE_OPS = {   # opcode: (length, cycles, kind) kind: plain, branch, wsync-able store
    0x8D: (3, 4, 'st'), 0x8E: (3, 4, 'st'), 0xAD: (3, 4, ''), 0xAE: (3, 4, ''), 0xDD: (3, 5, ''),
    0xCE: (3, 6, ''), 0xA2: (2, 2, ''), 0xA9: (2, 2, ''), 0xC9: (2, 2, ''), 0xE0: (2, 2, ''),
    0xE8: (1, 2, ''), 0xF0: (2, 0, 'br'), 0xD0: (2, 0, 'br'),
}   # CMP abs,X counted as 5 (4, +1 if it crosses a page): an upper bound
LINES = {'NTSC': 262, 'PAL': 312}
VBLANK_FROM = 248              # MAME 0.285 antic.h VBL_START; real vertical blank starts there too

def nine_paths(mem, start, stops):
    """Every path from `start`: list of (end address, cycles to the end, cycles to each WSYNC
    write). A path ends at the first STA WSYNC (cycles counted to its write cycle, the 4th) or at
    an address in `stops`. Branches: 2 cycles not taken, 3 taken, 4 taken across a page."""
    out, todo = [], [(start, 0)]
    while todo:
        pc, c = todo.pop()
        for _ in range(64):
            if pc in stops:
                out.append((pc, c, None)); break
            op = mem[pc]
            if op not in NINE_OPS:
                raise SystemExit(f'nine_check: unexpected opcode ${op:02X} at ${pc:04X}')
            ln, cy, kind = NINE_OPS[op]
            if kind == 'st' and (mem[pc + 1] | mem[pc + 2] << 8) == WSYNC:
                out.append((pc, c + 4, 'wsync')); break
            if kind == 'br':
                off = mem[pc + 1]; nxt = pc + 2
                tgt = nxt + (off - 256 if off & 0x80 else off)
                todo.append((tgt, c + (3 if tgt >> 8 == nxt >> 8 else 4)))
                pc, c = nxt, c + 2
                continue
            pc, c = pc + ln, c + cy
        else:
            raise SystemExit('nine_check: path too long')
    return out

def nine_proof(mem, lab):
    """Prove the 9-bit read loop's timing and coverage from the assembled bytes; returns text."""
    # NINE_N and NINE_FRAMES from the code: LDA #NINE_FRAMES; STA n9c; n9_frame: ... and
    # LDA #NINE_N; STA n9k; n9_align:
    fa, na = lab['n9_frame'], lab['n9_align']
    assert mem[fa - 5] == 0xA9 and mem[fa - 3] == 0x8D and mem[na - 5] == 0xA9 and mem[na - 3] == 0x8D
    frames, n_reads = mem[fa - 4], mem[na - 4]
    rd, top = lab['n9_rd'], lab['n9_top']
    assert mem[top] == 0x8D and (mem[top + 1] | mem[top + 2] << 8) == WSYNC, 'n9_top is not STA WSYNC'
    assert top + 3 == rd and mem[rd] == 0xAD and (mem[rd + 1] | mem[rd + 2] << 8) == RANDOM
    # 1. the read: the instruction after the WSYNC wait starts on cycle 104 or 105; its read is
    #    its 4th cycle, 107 or 108. No refresh cycle there, and no display DMA: the same cycle on
    #    every line.
    assert not any(t % LINE in STEALS for t in range(104, 109)), 'refresh near the WSYNC release'
    # 2. every path from the read back to STA WSYNC at n9_top writes it by cycle 103 of the next
    #    line, even if all nine refresh cycles fall in it, so the next read is one line later.
    paths = nine_paths(mem, rd, {lab['n9_next'], lab['n9_ok']})
    loop = [c for pc, c, k in paths if k == 'wsync']
    assert all(pc == top for pc, c, k in paths if k == 'wsync'), 'a path reaches another WSYNC'
    worst = RESUME + (max(loop) - 4) + 9 + 3          # first cycle of the read on 105, +9 refresh
    deadline = LINE + 103
    assert worst <= deadline, f'9-bit loop too slow: write on {worst - LINE} of the next line'
    # 3. the window: VCOUNT 4 is lines 8-9; allowing it to be seen from line 7, n9_align's write
    #    lands on that line or the next (its path is short), and the first read comes on the line
    #    after n9_align's wait ends: first read on lines 8 to 11, last one NINE_N - 1 lines later.
    ap = nine_paths(mem, lab['n9_frame'] + 7, set())  # after LDA VCOUNT; CMP #4; BNE (not taken)
    assert len(ap) == 1 and ap[0][0] == lab['n9_align'] and ap[0][1] + 9 < LINE
    first_lo, first_hi = 8, 11
    last = first_hi + n_reads - 1
    assert last < VBLANK_FROM, f'9-bit reads reach line {last}'
    # 4. coverage: on lines first_hi .. first_lo + NINE_N - 1 a read is certain in every frame, the
    #    frames are consecutive (the next VCOUNT 4 is in the next frame), and the poly moves 114
    #    clocks a line, so a run of 5 reads from line j starts at phase (j * 114) mod 511 (plus a
    #    constant). Every phase must start a run in some frame, on NTSC and on PAL.
    cover = {}
    for name, lines in LINES.items():
        starts = set(); need = None
        for f in range(frames):
            starts |= {(lines * f + j) % 511 for j in range(first_hi, first_lo + n_reads - 5 + 1)}
            if need is None and len(starts) == 511: need = f + 1
        assert need is not None, f'9-bit check: {frames} frames do not cover every phase on {name}'
        cover[name] = need
    return (f'9-bit check: read on cycle 107-108 of each line; slowest loop path writes WSYNC on '
            f'cycle {worst - LINE} of the next line (deadline 103, all 9 refresh cycles counted); '
            f'reads on lines {first_lo}-{last} at most ({n_reads} a frame); every phase covered after '
            + ', '.join(f'{v} frames {k}' for k, v in cover.items()) + f' ({frames} run)')

# ---------------------------------------------------------------- check against the assembled bytes
OPS = {   # opcode: (mnemonic, length, bus cycles)
    0x8D: ('STA abs', 3, 'RRRW'), 0xA9: ('LDA #', 2, 'RR'), 0xAD: ('LDA abs', 3, 'RRRR'),
    0xAE: ('LDX abs', 3, 'RRRR'), 0xAC: ('LDY abs', 3, 'RRRR'), 0x4C: ('JMP abs', 3, 'RRR'),
    0xC9: ('CMP #', 2, 'RR'), 0xC5: ('CMP zp', 2, 'RRR'), 0xEA: ('NOP', 1, 'RR'), 0x60: ('RTS', 1, ''),
}
SKCTL, RANDOM, WSYNC = 0xD20F, 0xD20A, 0xD40A

def load_xex(path):
    data = open(path, 'rb').read()
    mem = bytearray(0x10000)
    i = 0
    while i < len(data):
        if data[i:i + 2] == b'\xff\xff':
            i += 2
        a = data[i] | data[i + 1] << 8; b = data[i + 2] | data[i + 3] << 8
        mem[a:b + 1] = data[i + 4:i + 4 + b - a + 1]
        i += 4 + b - a + 1
    return mem

def load_labels(path):
    lab = {}
    for ln in open(path):
        m = re.match(r'al\s+([0-9A-Fa-f]+)\s+\.(\S+)', ln)
        if m:
            lab[m.group(2)] = int(m.group(1), 16)
    return lab

def trace(mem, start):
    """Execute from `start` (the instruction after INC WSYNC) and return its bus cycles from
    cycle 105, tagging SKCTL writes and RANDOM reads, plus a listing."""
    pc, cyc, listing, nread = start, [], [], 0
    while True:
        op = mem[pc]
        if op not in OPS:
            raise SystemExit(f'unexpected opcode ${op:02X} at ${pc:04X} in timed code')
        name, ln, pat = OPS[op]
        if op == 0x60:
            break
        opnd = mem[pc + 1] | (mem[pc + 2] << 8) if ln == 3 else mem[pc + 1] if ln == 2 else None
        tag = None
        if op == 0x8D and opnd == SKCTL:
            tag = 'w%d' % len([c for c in cyc if c[1] and c[1].startswith('w')])
        if op in (0xAD, 0xAE, 0xAC) and opnd == RANDOM:
            nread += 1; tag = 'r%d' % nread
        pcs = list(pat)
        for j, k in enumerate(pcs):
            cyc.append((k, tag if (j == len(pcs) - 1 and tag) else None))
        if not listing or listing[-1][1] != name or name not in ('CMP #',):
            listing.append((pc, name, opnd))
        pc = opnd if op == 0x4C else pc + ln
    return cyc, listing

def patch(mem, lab, jmp_label, sled_end_label, back):
    a = lab[sled_end_label] - back
    j = lab[jmp_label]
    assert mem[j] == 0x4C
    mem[j + 1] = a & 0xFF; mem[j + 2] = a >> 8

def check(binpath, labpath, mdpath=None):
    mem0 = load_xex(binpath); lab = load_labels(labpath)
    rows, bad = [], 0
    nsw = len(SWEEP)
    glen = []
    a = lab['grp_len']
    while mem0[a]:
        glen.append(mem0[a]); a += 1
    grp = [g for g, n in enumerate(glen) for _ in range(n)]
    if len(grp) != nsw:
        raise SystemExit(f'grp_len covers {len(grp)} clocks, the sweep has {nsw}')
    for i, k in enumerate(SWEEP):
        mem = bytearray(mem0)
        bp, bg, bk = (mem[lab['sw_back_p'] + i], mem[lab['sw_back_g'] + i], mem[lab['sw_back_k'] + i])
        patch(mem, lab, 'sw_jp', 'sw_sledp_end', bp)
        patch(mem, lab, 'sw_jg', 'sw_sledg_end', bg)
        patch(mem, lab, 'sw_jk', 'sw_sledk_end', bk)
        cyc, _ = trace(mem, lab['sw_jp'])
        r = run(cyc)
        ok = r is not None and r['w1'] - r['w0'] == GAP and r['r1'] - r['w1'] == k
        bad += not ok
        steals = refresh_steals(r['w1'], r['r1']) if r else None
        if steals != grp[i]:
            ok = False
            print(f'clock {k}: {steals} refresh cycles in the trace, grp_len says group {grp[i]}')
            bad += 1
        rows.append((k, bp + 3, bg + 3, bk + 3, r and r['w0'] % LINE, r and r['w1'] % LINE,
                     r and r['r1'] % LINE, steals, ok))
    bzrows = []
    for c3, pre in ((219, 'bza'), (221, 'bzb')):
        mem = bytearray(mem0)
        b = [mem[lab[f'bz_back_{c3}'] + j] for j in range(5)]
        for n, v in zip('pg123', b):
            patch(mem, lab, f'{pre}_j{n}', f'{pre}_sled{n}_end', v)
        cyc, listing = trace(mem, lab[f'{pre}_jp'])
        r = run(cyc)
        got = (r['r1'] - r['w1'], r['r2'] - r['w1'], r['r3'] - r['w1']) if r else None
        ok = r is not None and r['w1'] - r['w0'] == GAP and got == BZ_READS[c3]
        bad += not ok
        steals = [t % LINE for t in range(r['w0'], r['r3'] + 1) if t % LINE in STEALS] if r else []
        bzrows.append((c3, [x + 3 for x in b], r, got, ok, len(steals), listing))
    gbad = sum(1 for x in rows if x[7] != grp[x[0] - SWEEP.start])
    print(f'refresh groups: {len(glen)} in grp_len, {nsw - gbad} of {nsw} clocks match the traced code')
    nine = nine_proof(mem0, lab)
    print(nine)
    print(f'sweep: {nsw - sum(1 for x in rows if not x[-1])} of {nsw} clocks on target; '
          f'Battlezone mode: ' + ', '.join(f'{c}: {"ok" if ok else "FAIL"} {got}' for c, _, _, got, ok, _, _ in bzrows))
    if mdpath:
        w = []
        w.append('# Timing proof (generated by `tools/timing.py check`)\n')
        w.append('Every row below comes from running the assembled bytes of the trial routine in '
                 '`dist/pokeyreset.xex`, with that row\'s delays patched in, through the cycle model in '
                 '`tools/timing.py` (114 cycles a line; refresh DMA on cycles 25, 29, ..., 57; the CPU '
                 'starts the instruction after INC WSYNC on cycle 105). "Clock" is counted from the write cycle '
                 'of `STA SKCTL` (#7) to the read cycle of `LDA RANDOM`, as on Battlezone. Columns "w0", '
                 '"w7", "read" give the horizontal cycle (0-113) of the two SKCTL writes and the read.\n')
        w.append('## Battlezone mode\n')
        for c3, ds, r, got, ok, ns, listing in bzrows:
            w.append(f'Third read at {c3}: delays (P, G, 1, 2, 3) = {ds}; reset gap {r["w1"] - r["w0"]} clocks; '
                     f'reads at {got[0]}, {got[1]}, {got[2]}; {ns} refresh cycles stolen from the first SKCTL '
                     f'write to the last read; {"OK" if ok else "FAIL"}.\n')
            w.append('Horizontal cycle of each event: SKCTL=0 write {}, SKCTL=7 write {}, reads {}, {}, {}.\n'.format(
                r['w0'] % LINE, r['w1'] % LINE, r['r1'] % LINE, r['r2'] % LINE, r['r3'] % LINE))
        w.append('Executed instruction sequence (third read at 221; sleds shown once):\n')
        w.append('```')
        for pc, name, opnd in bzrows[1][6]:
            o = '' if opnd is None else (f' ${opnd:04X}' if name.endswith('abs') else f' ${opnd:02X}')
            w.append(f'${pc:04X}  {name}{o}')
        w.append('```\n')
        w.append('## 9-bit check\n')
        w.append(nine[0].upper() + nine[1:] + '.\n')
        w.append('## Sweep\n')
        w.append('| Clock | Delay P | Delay G | Delay K | w0 | w7 | read | Refresh cycles between w7 and read | OK |')
        w.append('|---|---|---|---|---|---|---|---|---|')
        for row in rows:
            w.append('| ' + ' | '.join(str(x) for x in row[:-1]) + f' | {"yes" if row[-1] else "NO"} |')
        open(mdpath, 'w').write('\n'.join(w) + '\n')
        print(f'wrote {mdpath}')
    if bad:
        raise SystemExit(f'{bad} timing failures')

if __name__ == '__main__':
    if len(sys.argv) >= 3 and sys.argv[1] == 'gen':
        gen(sys.argv[2])
    elif len(sys.argv) >= 4 and sys.argv[1] == 'check':
        check(sys.argv[2], sys.argv[3], sys.argv[4] if len(sys.argv) > 4 else None)
    else:
        print(__doc__); sys.exit(2)

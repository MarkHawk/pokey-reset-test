#!/usr/bin/env python3
"""pokeymodel.py [trials.csv ...]: a POKEY "what-if" model for the game-start TEMP1 race (REPORT 12.5).

MODEL, not a measurement of hardware. Part 1 reimplements RANDOM as MAME 0.285 does
(src/devices/sound/pokey.cpp, tag mame0285) and checks it against startrace logs. Part 2
asks what a real chip might do instead, and what that would mean for the odds of the
dangerous pair (TEMP1 = $88 with INTCT bit 6 set) per game start.

MAME 0.285 facts used (read from the source):
- POKEY is clocked at BZONE_MASTER_CLOCK/8 = 1.512 MHz, the same as the CPU (bzone_a.cpp).
- AUDCTL is 0 in Battlezone (the only write, $7A12, stores ROM byte $7884 = $00), so RANDOM
  is (poly17[p17] >> 8) & $FF, never the 9-bit poly.
- poly17 is built from an all-ones LFSR (poly_init_9_17); p17 counts POKEY clocks since the
  reset was released and is held at 0 while SKCTL bits 0-1 are 0.
- write() is deferred through scheduler().synchronize(callback); read() calls synchronize()
  but returns the state POKEY has run to so far, i.e. the last scheduler sync point before
  the read. So each read in MAME returns poly17 at the previous sync, not at the read.
"""
import csv, glob, gzip, os, sys, collections
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

# ---------- MAME's poly17 (pokey.cpp poly_init_9_17, size 17) ----------
def make_poly17():
    lfsr, out = 0x1FFFF, []
    for _ in range(0x1FFFF):
        in8 = ((lfsr >> 8) ^ (lfsr >> 13)) & 1
        in0 = lfsr & 1
        lfsr >>= 1
        lfsr = (lfsr & 0xFF7F) | (in8 << 7)
        lfsr = (in0 << 16) | lfsr
        out.append(lfsr)
    return out
P17 = make_poly17()
N17 = len(P17)                       # 131071
def rnd(p): return (P17[p % N17] >> 8) & 0xFF

# ---------- ROBCHK: TEMP1 from the angle read and the halving read ----------
# The sine is floor(32768 sin(2 pi a / 256)), quarter-wave mirrored. For every angle ROBCHK can
# use at game start (0-16) it is equal to the game's own table (checked in the lab notebook
# against tools/temp1.py; no game data is used here).
import math
def sin16(a):
    a &= 0xFF
    def q(a):
        if a >= 0x41: a = (a ^ 0x7F) + 1
        return min(0x7FFF, math.floor(32768 * math.sin(2 * math.pi * a / 256)))
    return q(a) if a < 0x80 else (-q(a & 0x7F)) & 0xFFFF
def asr16(v): return ((v >> 1) | (v & 0x8000)) & 0xFFFF
def temp1_of(v6, r1, r2):
    ang = (r1 & 0x0F) if v6 else (~(r1 & 0x0F)) & 0xFF
    s = sin16(ang); v = (s - asr16(asr16(s))) & 0xFFFF
    if r2 & 1: v = asr16(v)
    return v & 0xFF
def danger(r1, r2): return (r1 & 0x0F) == 3 and (r2 & 1) == 1      # TEMP1 = $88 when bit 6 set
# Danger rule (v1.2): angle read at clock 96, halving read at clock 221 only. In ROBCHK the halving
# read is at 221 on every start with INTCT bit 6 set and angle nibble 1-15 (the only starts that can
# give TEMP1=$88: nibble 3), at 219 only with bit 6 clear, and at 218 with bit 6 set and nibble 0
# (bz-scorebug ext/derived/bzone.dis; MAME: 714 starts, 221/219/218 = 588/118/8). v1.0 to v1.1.1
# also counted the read at 219.
DANGER_C3 = 221

READS = {'bzone': ('69E8', '6A47', '6A7D'), 'bzonea': ('69E8', '6A47', '6A7D'), 'bzonec': ('640B', '646A', '64A0')}

# ---------- Part 1: MAME check against logs ----------
def load(paths):
    out = []
    for p in paths:
        op = gzip.open if p.endswith('.gz') else open
        try:
            rows = list(csv.DictReader(op(p, 'rt')))
        except (OSError, EOFError, csv.Error):
            continue
        for r in rows:
            if r.get('started') != '1' or '/' not in (r.get('rnd') or ''): continue
            reads = []
            for e in r['rnd'].split():
                pc, rest = e.split(':', 1)
                val, cyc = rest.split('/')
                val = int(val.split('>')[0], 16)          # value POKEY gave (before any injection)
                reads.append((pc, val, int(cyc)))
            if len(reads) == 3: out.append((p, int(r['intct'], 16), reads))
    return out

def mame_check(trials):
    print('=== Part 1: MAME 0.285 RANDOM model vs logged reads ===')
    exact = near = other = 0
    gap_hist = collections.Counter(); cyc = collections.Counter()
    for _, _, reads in trials:
        prev = 0
        cyc[tuple(c for _, _, c in reads)] += 1
        for k, (pc, v, c) in enumerate(reads):
            if rnd(prev) == v:
                exact += 1
            else:
                ps = [p for p in range(prev + 1, c + 1) if rnd(p) == v]
                if ps: near += 1; gap_hist[k] += 1
                else: other += 1
            prev = c
    n = exact + near + other
    print(f'{len(trials)} starts, {n} reads. Read cycles after SKCTL=7 (count): '
          + ', '.join(f'{k}: {v}' for k, v in cyc.most_common(6)))
    print(f'  value = poly at the previous read (no other sync between): {exact} ({100*exact/max(n,1):.2f}%)')
    print(f'  value = poly at some clock between the previous read and this one (an extra scheduler '
          f'sync, e.g. a timer): {near} ({100*near/max(n,1):.2f}%) by read {dict(sorted(gap_hist.items()))}')
    print(f'  not explained: {other}')
    return cyc

# ---------- Part 2: real-chip what-ifs ----------
def scenario_report(c2, c3s, w_lo, w_hi, f_store, games_week=300):
    """c2: angle read cycle; c3s: {halving read cycle: share}. Real chip: value at the read's own clock."""
    res = []
    def odds(pp):  # per game start: window x bit 6 x pair x store reaches the score
        return w_lo * 0.5 * pp * f_store, w_hi * 0.5 * pp * f_store
    def add(name, pp, note=''):
        lo, hi = odds(pp)
        res.append((name, pp, lo, hi, note))
    # baseline: exact sampling at the read clock
    p0 = sum(s for c3, s in c3s.items() if danger(rnd(c2), rnd(c3)))
    vals = ', '.join(f'${rnd(c2):02X}/${rnd(c3):02X} (c3={c3})' for c3 in c3s)
    add('real, exact (value at the read clock)', p0, vals)
    # (b) release or read timing off by d clocks (fixed per board), both reads shifted alike,
    #     or the two reads shifted independently
    for d in range(-4, 5):
        if d == 0: continue
        pp = sum(s for c3, s in c3s.items() if danger(rnd(c2 + d), rnd(c3 + d)))
        add(f'(b) release/read offset {d:+d} clocks, both reads', pp,
            ', '.join(f'${rnd(c2+d):02X}/${rnd(c3+d):02X}' for c3 in c3s))
    ind = [(da, dh) for da in range(-4, 5) for dh in range(-4, 5)
           if any(danger(rnd(c2 + da), rnd(c3 + dh)) for c3 in c3s)]
    # (a) poly keeps running through SKCTL=0: phase at release uniform over the 131071 states
    pa = sum(s * sum(1 for q in range(N17) if danger(rnd(q + c2), rnd(q + c3))) / N17 for c3, s in c3s.items())
    add('(a) reset ineffective, poly free-running', pa)
    # (c) poly starts from another fixed state q (per chip): fraction of states that are dangerous
    perq = collections.Counter()
    for q in range(N17):
        perq[sum(s for c3, s in c3s.items() if danger(rnd(q + c2), rnd(q + c3)))] += 1
    dq = {k: v for k, v in perq.items() if k > 0}
    # (d) CPU/POKEY clock phase: each read samples the poly one clock late with probability e
    #     (edge sampling); per-board phase is (b) with d in {0, +1}
    #     around every base offset d0 in -4..+3; rows only where the pair can occur
    for d0 in range(-4, 4):
        for e in (0.001, 0.01, 0.1, 0.5):
            pp = 0.0
            for c3, s in c3s.items():
                for da, pa_ in ((d0, 1 - e), (d0 + 1, e)):
                    for dh, ph in ((d0, 1 - e), (d0 + 1, e)):
                        if danger(rnd(c2 + da), rnd(c3 + dh)): pp += s * pa_ * ph
            if pp > 0 and d0 != -2:
                add(f'(d) base offset {d0:+d}, each read 1 clock late with p={e}', pp)
    # (c) as odds: a dangerous chip (P(pair) 0.5 or 1), and the fleet average (5.47% of chips)
    frac = sum(perq[k] * k for k in perq) / N17
    add('(c) other start state, fleet average over all states', frac)
    add('(c) other start state, one of the dangerous chips (P(pair) 0.5)', 0.5)
    add('(c) other start state, one of the dangerous chips (P(pair) 1)', 1.0)
    return res, ind, dq, perq

def fmt_interval(o, games_week):
    if o <= 0: return 'never'
    weeks = 1 / (o * games_week)
    if weeks < 1: return f'{weeks*7:.1f} days'
    if weeks < 104: return f'{weeks:.0f} weeks'
    return f'{weeks/52:.0f} years'

def main():
    paths = sys.argv[1:] or (glob.glob('out/run3/w*/c*-startrace-*/trials.csv*') + glob.glob('out/pv/*/trials.csv'))
    trials = load(paths)
    by_set = collections.defaultdict(list)
    for t in trials:
        s = 'bzonec' if t[2][0][0] == '640B' else 'bzone/bzonea'
        by_set[s].append(t)
    cycs = {}
    for s, ts in sorted(by_set.items()):
        print(f'--- {s}')
        cycs[s] = mame_check(ts)
    # sample of the MAME sequence after reset
    print('\nMAME RANDOM after reset, clocks 0-100: ' + ' '.join(f'{rnd(p):02X}' for p in range(101)))

    print('\n=== Part 2: real-chip what-ifs (MODEL) ===')
    W_LO, W_HI = 0.0064, 0.009          # share of game starts whose Start NMI lands in a window (measured)
    F_STORE = 32 / 211                  # bzonea, injected: TEMP1=$88 window starts that left HITS+1 non-zero
    GW = 300
    print(f'Odds per game start = window ({W_LO:.2%}-{W_HI:.2%}) x INTCT bit 6 (1/2) x P(pair) x '
          f'store reaches the score ({F_STORE:.0%}, bzonea injected; bzonec 0: it rewrites HITS+1). '
          f'Interval at {GW} games a week.')
    cs = cycs.get('bzone/bzonea')
    c2 = 96
    tot = sum(v for k, v in cs.items()) if cs else 0
    c3s = collections.Counter()
    for k, v in (cs or {}).items(): c3s[k[2]] += v / tot
    if c3s:
        print('halving read cycle shares, all starts: ' + ', '.join(f'{c}: {s:.2f}' for c, s in sorted(c3s.items())))
    # P(pair given bit 6): with INTCT bit 6 set the game reads the halving bit at 221 (218 only
    # with angle nibble 0, which cannot give $88), so the pair is judged at 221 alone
    c3s = {DANGER_C3: 1.0}
    print(f'halving read for the pair (INTCT bit 6 set): clock {DANGER_C3}')
    res, ind, dq, perq = scenario_report(c2, c3s, W_LO, W_HI, F_STORE)
    import math
    NT = 2000   # assumed game starts in Atari's testing (assumption, for the "never seen" column)
    print(f"\n| Behaviour | P(pair given bit 6) | Odds per start | Interval at {GW}/week | P(seen in {NT} test starts) | Reads (angle/halving) |")
    print('|---|---|---|---|---|---|')
    for name, pp, lo, hi, note in res:
        seen = 1 - math.exp(-NT * hi)
        print(f'| {name} | {pp:.4g} | {lo:.2g}-{hi:.2g} | {fmt_interval(hi, GW)} to {fmt_interval(lo, GW)} | {seen:.1%} | {note} |')
    print(f'\n(b) with the two reads shifted independently (angle d_a, halving d_h in -4..+4): '
          f'dangerous combinations: {ind or "none"}')
    n_d = sum(dq.values())
    print(f'(c) fixed start state per chip: {n_d} of {N17} states ({100*n_d/N17:.2f}%) give the pair on some starts; '
          f'per-start P(pair) for those: ' + ', '.join(f'{k:.2f}: {v}' for k, v in sorted(dq.items())))
    stuck = temp1_of(1, 0, 0), temp1_of(0, 0, 0)
    print(f'(c) stuck all-zero state (RANDOM always $00): TEMP1 ${stuck[0]:02X} (bit 6 set) / ${stuck[1]:02X}: never $88')

def identify(vals, cycles=(42, 96, 221)):
    """Which behaviour fits three RANDOM reads captured on real hardware after a game start
    (read at $69E8, $6A47, $6A7D; cycles after the SKCTL=7 write)."""
    print(f'reads {" ".join(f"${v:02X}" for v in vals)} at clocks {cycles}:')
    if list(vals) == [rnd(0), rnd(cycles[0]), rnd(cycles[1])]:
        print('  = MAME (each read returns the poly at the previous read): emulation lag, not a real chip')
    lag = list(vals) == [rnd(0), rnd(cycles[0]), rnd(cycles[1])]
    found = False
    for d in range(-8, 9):
        if all(rnd(c + d) == v for c, v in zip(cycles, vals)):
            print(f'  = poly from the MAME reset state, offset {d:+d} clocks: (b)' + (' exact' if d == 0 else '')); found = True
    qs = [q for q in range(N17) if all(rnd(q + c) == v for c, v in zip(cycles, vals))]
    if qs and not found:
        print(f'  = poly from another start state, index {qs[:5]}: (c) if the same every game start, (a) if it changes')
    if not qs and not lag:
        print('  no single poly position fits all three: reads not from one poly run (check the capture)')
    r1, r2 = vals[1], vals[2]
    print(f'  TEMP1 with INTCT bit 6 set: ${temp1_of(1, r1, r2):02X}' + ('  << DANGEROUS ($88)' if danger(r1, r2) else ''))

# ---------- --sweep: a pokeyreset (Atari 8-bit) sweep ----------
def read_sweep(path):
    """Either the machine-readable file (lines: clock main n alt altn others), or a typed copy of
    the program's raw-data screen (lines 'CCC HEXHEX...' and 'CCC:MM/NN AA/NN' entries)."""
    import re
    main, cnt, alt, altn, oth = {}, {}, {}, {}, {}
    raw_rows, var = [], []
    for ln in open(path):
        ln = ln.strip().upper()
        if not ln or ln.startswith('#'): continue
        f = ln.split()
        if len(f) == 6 and all(re.fullmatch(r'[0-9A-F]+', x) for x in f) and f[0].isdigit():
            k = int(f[0]); main[k] = int(f[1], 16); cnt[k] = int(f[2]); alt[k] = int(f[3], 16)
            altn[k] = int(f[4]); oth[k] = int(f[5]); continue
        m = re.fullmatch(r'(\d{3}) ([0-9A-F]+)', ln)
        if m:
            raw_rows.append((int(m.group(1)), m.group(2))); continue
        var += re.findall(r'(\d{3}):([0-9A-F]{2})/\s*(\d+) ([0-9A-F]{2})/\s*(\d+)(\*?)', ln)
    for k0, hx in raw_rows:
        for i in range(0, len(hx) - 1, 2):
            k = k0 + i // 2; main[k] = int(hx[i:i + 2], 16); cnt.setdefault(k, 64); altn.setdefault(k, 0)
            alt.setdefault(k, 0); oth.setdefault(k, 0)
    for k, mv, mn, av, an, star in var:
        k = int(k); main[k] = int(mv, 16); cnt[k] = int(mn); alt[k] = int(av, 16); altn[k] = int(an)
        oth[k] = 1 if star else 0
    ks = sorted(main)
    return ks, main, cnt, alt, altn, oth

def crc16(data):
    c = 0xFFFF
    for b in data:
        c ^= b << 8
        for _ in range(8):
            c = ((c << 1) ^ 0x1021) & 0xFFFF if c & 0x8000 else (c << 1) & 0xFFFF
    return c

def sweep(path, machine=()):
    ks, main, cnt, alt, altn, oth = read_sweep(path)
    n = len(ks)
    print(f'{path}: {n} clocks ({ks[0]}-{ks[-1]})')
    if ks != list(range(20, 261)):
        print('  warning: expected clocks 20-260; missing ' + ', '.join(str(k) for k in range(20, 261) if k not in main))
    cv = crc16([main[k] for k in ks])
    cn = crc16([b for k in ks for b in (cnt[k], alt[k] if altn[k] else 0, altn[k])])
    print(f'  sweep codes V-{cv:04X} N-{cn:04X} (compare with the screen)')
    varied = [k for k in ks if cnt[k] < 64]
    print(f'  steady {n - len(varied)}, varied {len(varied)}' + (': ' + ', '.join(
        f'{k} ${main[k]:02X}x{cnt[k]}/${alt[k]:02X}x{altn[k]}' + ('+' if oth[k] else '') for k in varied[:20]) if varied else ''))
    fits = {d: sum(1 for k in ks if main[k] == rnd(k + d)) for d in range(-16, 17)}
    bd = max(fits, key=lambda d: (fits[d], -abs(d)))
    print('  matches with the poly from the reset state, by offset: ' +
          ' '.join(f'{d:+d}:{fits[d]}' for d in range(-6, 7)))
    # the same alignment against other readings of the bits, in case a chip differs
    for name, f in (('complemented', lambda v: v ^ 0xFF),
                    ('bit-reversed', lambda v: int(f'{v:08b}'[::-1], 2))):
        alt_fit = max(sum(1 for k in ks if f(main[k]) == rnd(k + d)) for d in range(-16, 17))
        if alt_fit > fits[bd]:
            print(f'  note: the {name} values fit better ({alt_fit} of {n})')
    cls = None
    if fits[bd] >= 0.95 * n:
        up = [k for k in varied if altn[k] and alt[k] == rnd(k + bd + 1)]
        dn = [k for k in varied if altn[k] and alt[k] == rnd(k + bd - 1)]
        if up or dn:
            lo = bd if up else bd - 1
            cls = f'(d) edge between {lo:+d} and {lo + 1:+d} clocks ({len(up) + len(dn)} clocks show both)'
        else:
            cls = '(b) exact: offset 0' if bd == 0 else f'(b) fixed offset {bd:+d} clocks'
        cls += f'; {fits[bd]} of {n} clocks match'
    else:
        distinct = len(set(main.values()))
        if distinct <= 40:
            held = sum(1 for a, b in zip(ks, ks[1:]) if main[a] == main[b])
            past = sum(1 for k in ks if main[k] in {rnd(j) for j in range(0, k + 1)})
            cls = (f'emulator lag: only {distinct} distinct values in {n} clocks, {held} held from the '
                   f'clock before, {past} of {n} equal to the poly at an earlier clock (not a real chip)')
        elif len(varied) > n / 2:
            cls = '(a) free-running: most clocks vary between trials (the reset does not reset the poly)'
        else:
            seq = [main[k] for k in ks]
            best = (0, None)
            for q in range(N17):
                if rnd(q + ks[0]) != seq[0] or rnd(q + ks[1]) != seq[1]: continue
                mm = sum(1 for k in ks if rnd(q + k) == main[k])
                if mm > best[0]: best = (mm, q)
            if best[0] >= 0.95 * n:
                cls = f'(c) other start state: index {best[1]}, {best[0]} of {n} clocks match'
            else:
                cls = f'no fit: best offset {bd:+d} matches {fits[bd]} of {n}; best start state {best[0]}'
    print('  behaviour: ' + cls)
    a = main.get(96); h = [main.get(219), main.get(221)]
    if a is not None and None not in h:
        t = temp1_of(1, a, h[1])
        print(f'  Battlezone reads from the sweep: 42 ${main[42]:02X}, 96 ${a:02X}, 219 ${h[0]:02X}, 221 ${h[1]:02X}; '
              f'TEMP1 (INTCT bit 6 set, halving read at 221) ${t:02X}' +
              ('  << DANGEROUS ($88)' if danger(a, h[1]) else '  (not dangerous)'))
    if ks == list(range(20, 261)):
        f = atari_fields(ks, main, cnt, alt, altn)
        m = [x.upper() for x in machine]
        f['pal'] = 1 if 'PAL' in m else 0
        f['xl'] = 0 if '800' in m or '400' in m or '400/800' in m else 1
        f['nine'] = 2 if '9FAIL' in m or '9NOTSEEN' in m else 1   # the 9-bit check is not in the sweep data
        print('  best offset by refresh group (first-last clock: offset, matches): ' + ', '.join(
            f'{a}-{b}: {d:+d} {mm}/{n}' for a, b, d, mm, n in group_offsets(main)))
        tg = (f'; first split at clock {groups()[f["tgrp"]][0]}, ' +
              (f'best offset {f["toff"]:+d}' if f['toff'] is not None else 'no fit')) if f['tcheck'] == 2 else ''
        print(f'  timing check: {TCHECK[f["tcheck"]]}{tg}')
        print(f'  behaviour name: {behaviour_name(f)}')
        c = code_encode(f)
        v = verdict_of(f)
        wob = v == 2 or (v != 3 and any(cnt[k] < 64 for k in list(range(90, 101)) + list(range(215, 226))))
        print('  verdict screen asks for the deep scan (varied near clocks 96/219/221, or rare): ' +
              ('yes' if wob else 'no'))
        print(f'  result code for {"PAL" if f["pal"] else "NTSC"} {"XL/XE" if f["xl"] else "400/800"}: '
              f'{c[:5]}-{c[5:10]}-{c[10:]} ({VERDICTS[verdict_of(f)]})')
        for bz in [x for x in machine if x.lower().endswith('.txt')]:
            trials, tri = read_bz(bz)
            n88 = deep_n88(tri)
            c2 = code2_encode(f, trials, n88)
            print(f'  deep scan {bz}: {trials:,} trials, {len(tri)} triples kept; TEMP1=$88 (221 trials only) '
                  f'{n88:,}; at 219 as well, as v1.1.1 counted: '
                  f'{sum(n for r1, r2, r3, c3, n in tri if danger(r2, r3)):,}')
            print(f'  combined code: {c2[:4]}-{c2[4:8]}-{c2[8:12]}-{c2[12:]}')

def atari_fields(ks, main, cnt, alt, altn):
    """The program's own analysis (src/pokeyreset.s, analyse), step for step, for the code."""
    n = len(ks)
    varied = sum(1 for k in ks if cnt[k] < 64)
    fits = {d: sum(1 for k in ks if main[k] == rnd(k + d)) for d in range(-16, 17)}
    bestd = -16
    for d in range(-16, 17):
        if fits[d] > fits[bestd]: bestd = d
    bestm = fits[bestd]
    f = {'version': 1, 'varied': varied, 'bestm': bestm, 'param': bestd}
    if bestm >= 229:
        edge = None
        for d in (bestd + 1, bestd - 1):
            for k in ks:
                if altn[k] and alt[k] == rnd(k + d): edge = bestd if d == bestd + 1 else bestd - 1
        if edge is not None: f['class'], f['param'] = 2, edge
        else: f['class'] = 0 if bestd == 0 else 1
    elif len(set(main[k] for k in ks)) <= 40:
        f['class'], f['param'] = 3, len(set(main[k] for k in ks))
    elif varied >= 121:
        f['class'], f['param'] = 4, 0
    else:
        q = None
        for pos in range(N17 - 1):          # first state whose first 21 clocks match and 229+ in all
            if rnd(pos) != main[ks[0]]: continue
            seq = [rnd(pos + i) for i in range(n)]
            if seq[:21] != [main[k] for k in ks[:21]]: continue
            if sum(1 for i, k in enumerate(ks) if seq[i] == main[k]) >= 229:
                q = (pos - 20) % N17; break
        if q is None: f['class'], f['param'] = 6, bestd
        else: f['class'], f['param'] = 5, q
    f['danger'] = danger_field(main, alt, altn)
    f['crcv'] = crc16([main[k] for k in ks])
    f['tcheck'], f['tgrp'], f['toff'] = timing_check(main, f)
    f['param'] &= 0x1FFFF
    return f

def danger_field(main, alt, altn, c3s=(DANGER_C3,)):
    """The danger field (0 none, 1 sometimes, 2 always) as analyse sets it: angle read at 96,
    halving read at each clock in c3s (v1.2: 221 only; v1.0 to v1.1.1: 219 and 221)."""
    if any(danger(main[96], main[c]) for c in c3s): return 2
    angles = [main[96]] + ([alt[96]] if altn[96] else [])
    halves = [v for c in c3s for v in [main[c]] + ([alt[c]] if altn[c] else [])]
    return 1 if any(danger(x, y) for x in angles for y in halves) else 0

def read_bz(path):
    """A deep scan's kept triples as tools/mame_check.lua saves them (bz.txt): a line
    'trials N complete C', then 'R1 R2 R3 CLOCK COUNT' per triple."""
    trials, tri = 0, []
    for ln in open(path):
        f = ln.split()
        if f[:1] == ['trials']: trials = int(f[1])
        elif len(f) == 5: tri.append((int(f[0], 16), int(f[1], 16), int(f[2], 16), int(f[3]), int(f[4])))
    return trials, tri

def deep_n88(triples):
    """TEMP1=$88 trials in a deep scan (as count88): triples (r1, r2, r3, halving clock, count);
    only 221 trials count."""
    return sum(n for r1, r2, r3, c3, n in triples if c3 == DANGER_C3 and danger(r2, r3))

# refresh groups of the sweep: runs of clocks with the same number of refresh cycles between the
# SKCTL=7 write and the read, from the cycle model in tools/timing.py (as the program's grp_len)
_GROUPS = None
def groups():
    global _GROUPS
    if _GROUPS is None:
        import timing
        k, _GROUPS = 20, []
        for _, n in timing.group_runs(timing.sweep_groups()):
            _GROUPS.append(list(range(k, k + n))); k += n
    return _GROUPS

def _group_fits(main, clocks):
    return {d: sum(1 for k in clocks if main[k] == rnd(k + d)) for d in range(-16, 17)}

def timing_check(main, f):
    """The program's timing check (src/pokeyreset.s, timing_check): (tcheck, first split group,
    its best offset or None). tcheck 0: no fixed offset to check; 1 OK; 2 SPLIT."""
    if f['class'] not in (0, 1, 2, 6): return 0, None, None
    lo = f['param']                     # bestd, or the edge's lower offset (signed here)
    allowed = {lo, lo + 1} if f['class'] == 2 else {lo}
    for g, clocks in enumerate(groups()):
        m = _group_fits(main, clocks)
        best = -16                      # the first offset from -16 with the most matches
        for d in range(-16, 17):
            if m[d] > m[best]: best = d
        am = max(m[d] for d in allowed)
        if am == 0 or am < m[best]:     # SPLIT; the best offset only if it fits over half the group
            return 2, g, best if m[best] > len(clocks) // 2 else None
    return 1, None, None

def group_offsets(main):
    """Best offset (and its count) in each refresh group, for the report."""
    out = []
    for clocks in groups():
        m = _group_fits(main, clocks)
        best = max(m, key=lambda d: (m[d], -abs(d)))
        out.append((clocks[0], clocks[-1], best, m[best], len(clocks)))
    return out

# ---------- --code: the result code on pokeyreset's verdict screen ----------
CODE_ALPHA = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ'      # no 0, O, 1 or I
CLASSES = ['exact (offset 0)', 'fixed offset', 'edge', 'emulator lag', 'free-running',
           'other start state', 'no fit']
VERDICTS = {0: 'INNOCENT', 1: 'MATCH', 2: 'OTHER BEHAVIOUR', 3: 'MAME-LIKE'}   # the screen's names
CODE_FIELDS = [('version', 2), ('class', 3), ('param', 17), ('pal', 1), ('xl', 1), ('danger', 2),
               ('varied', 8), ('bestm', 8), ('crcv', 16)]                       # quick code, 14 characters
CODE2_FIELDS = [('version', 2), ('class', 3), ('param', 17), ('pal', 1), ('xl', 1), ('danger', 2),
                ('crcv', 16), ('complete', 1), ('trialsk', 10), ('n88', 15)]   # after a deep scan, 16
# v1.2 (version 3 in both lengths): the sweep digest is its low 12 bits, then the timing check
# and the 9-bit check. v1.0 to v1.1.1 wrote version 1 (14 characters) and 2 (16), as above.
CODE3_FIELDS = [('version', 2), ('class', 3), ('param', 17), ('pal', 1), ('xl', 1), ('danger', 2),
                ('varied', 8), ('bestm', 8), ('crcv12', 12), ('tcheck', 2), ('nine', 2)]
CODE4_FIELDS = [('version', 2), ('class', 3), ('param', 17), ('pal', 1), ('xl', 1), ('danger', 2),
                ('crcv12', 12), ('tcheck', 2), ('nine', 2), ('complete', 1), ('trialsk', 10), ('n88', 15)]
TCHECK = {0: 'not possible (no fixed offset to check)', 1: 'OK (one offset fits all 19 refresh groups)',
          2: 'SPLIT (a refresh group fits another offset: points to the program\'s timing, not the chip; the verdict stands)',
          3: '?'}
NINE = {0: 'not run', 1: 'OK (00 DF EE 16 B9 seen)', 2: 'NOT SEEN (00 DF EE 16 B9; information only)', 3: '?'}
DEEP_TRIALS = 1 << 20

def code_check(data, nbits):
    """CRC-16/CCITT-FALSE of the data bits padded with zeros to whole bytes, low 12 bits."""
    nbytes = (nbits + 7) // 8
    v = data << (8 * nbytes - nbits)
    return crc16([(v >> (8 * i)) & 0xFF for i in range(nbytes - 1, -1, -1)]) & 0xFFF

def _pack(f, fields):
    v, n = 0, 0
    for name, w in fields:
        v = (v << w) | (f[name] & ((1 << w) - 1)); n += w
    return v, n

def code_encode(f):
    """The quick code (14 characters) the verdict screen shows after the sweep (v1.2, version 3)."""
    v, n = _pack(dict(f, version=3, crcv12=f['crcv'] & 0xFFF), CODE3_FIELDS)
    v = (v << 12) | code_check(v, n)
    return ''.join(CODE_ALPHA[(v >> (5 * (13 - i))) & 31] for i in range(14))

def n88_field(count):
    return count if count < 1 << 14 else (1 << 14) | (count >> 7)

def code2_encode(f, trials, n88):
    """The combined code (16 characters) after a deep scan of `trials` trials, n88 of them TEMP1=$88."""
    g = dict(f, version=3, crcv12=f['crcv'] & 0xFFF, complete=int(trials >= DEEP_TRIALS),
             trialsk=1023 if trials >= DEEP_TRIALS else trials >> 10, n88=n88_field(n88))
    v, n = _pack(g, CODE4_FIELDS)
    v = (v << 12) | code_check(v, n)
    return ''.join(CODE_ALPHA[(v >> (5 * (15 - i))) & 31] for i in range(16))

def behaviour_name(f):
    """The behaviour name the verdict screen prints (src/pokeyreset.s, put_class)."""
    c, p = f['class'], f['param'] & 0x1FFFF
    d = p - (1 << 17) if p & 0x10000 else p
    def sd(x): return f'{x:+d}' if x else '0'          # as putsd prints it
    if c == 0: return 'OFFSET 0'
    if c == 1: return {7: 'ALTIRRA-LIKE +7', -2: 'OFFSET -2'}.get(d, f'OFFSET {sd(d)} CLOCKS')
    if c == 2: return f'EDGE {sd(d)}/{sd(d + 1)} CLOCKS'
    if c == 3: return 'MAME-LIKE'
    if c == 4: return 'FREE-RUNNING, NO RESET'
    if c == 5: return f'OTHER START STATE {p}'
    return 'OTHER: SEE RAW DATA'

def verdict_of(f):
    if f['class'] == 3: return 3
    if f['danger']: return 1
    return 0 if f['class'] in (0, 1) else 2

def code_decode(text):
    t = ''.join(ch for ch in text.upper() if ch.isalnum())
    bad = [ch for ch in t if ch not in CODE_ALPHA]
    if bad:
        hint = {'0': 'O or 0 are never used (perhaps D or Q?)', 'O': 'O or 0 are never used (perhaps D or Q?)',
                '1': '1 or I are never used (perhaps L or J?)', 'I': '1 or I are never used (perhaps L or J?)'}
        raise ValueError('not in the code alphabet: ' + ', '.join(f'{c} ({hint.get(c, "")})' for c in bad))
    if len(t) not in (14, 16):
        raise ValueError(f'a code has 14 characters (16 after a deep scan), this has {len(t)}')
    v = 0
    for ch in t: v = (v << 5) | CODE_ALPHA.index(ch)
    ver = v >> (5 * len(t) - 2)         # the top 2 bits: 3 is v1.2 (both lengths), 1 and 2 earlier
    if len(t) == 14: fields = CODE3_FIELDS if ver == 3 else CODE_FIELDS
    else: fields = CODE4_FIELDS if ver == 3 else CODE2_FIELDS
    chk, data = v & 0xFFF, v >> 12
    f, x = {'length': len(t)}, data
    for name, n in reversed(fields):
        f[name] = x & ((1 << n) - 1); x >>= n
    f['ok'] = chk == code_check(data, sum(n for _, n in fields))
    p = f['param']
    f['signed'] = p - (1 << 17) if p & 0x10000 else p
    if len(t) == 16:
        f['trials'] = DEEP_TRIALS if f['complete'] else f['trialsk'] << 10
        f['n88_count'] = f['n88'] if f['n88'] < 1 << 14 else (f['n88'] & 0x3FFF) << 7
        f['n88_exact'] = f['n88'] < 1 << 14
    return f

def code_report(text):
    f = code_decode(text)
    print(f'code {text.upper()}: check ' + ('OK' if f['ok'] else 'FAILED (a character is wrong)'))
    v3 = f['version'] == 3
    if not v3 and f['version'] != (1 if f['length'] == 14 else 2):
        print(f'  unknown version {f["version"]} for a {f["length"]}-character code')
    print(f'  program: ' + ('v1.2 (version 3; danger from the halving read at 221)' if v3 else
                            'v1.0 to v1.1.1 (danger from the halving read at 219 or 221)'))
    c = f['class']
    what = CLASSES[c] if c < len(CLASSES) else f'class {c}?'
    if c in (0, 1, 6): what += f', best offset {f["signed"]:+d} clocks'
    elif c == 2: what += f' between {f["signed"]:+d} and {f["signed"] + 1:+d} clocks'
    elif c == 3: what += f': {f["param"]} distinct values in 241 clocks'
    elif c == 5: what += f': index {f["param"]}'
    if f['length'] == 14:
        print(f'  quick scan (sweep) only: complete')
        print(f'  behaviour: {what}; {f["bestm"]} of 241 clocks fit at that offset')
        print(f'  {f["varied"]} of 241 clocks varied; danger ' + ['none', 'sometimes TEMP1=$88', 'always TEMP1=$88 (bit 6 starts)', '?'][f['danger']])
    else:
        print(f'  sweep: behaviour: {what}; danger ' + ['none', 'sometimes TEMP1=$88', 'always TEMP1=$88 (bit 6 starts)', '?'][f['danger']])
        if f['complete']:
            print(f'  deep scan: complete, {DEEP_TRIALS:,} trials')
        else:
            print(f'  deep scan: INCOMPLETE (stopped early): {f["trials"]:,} to {f["trials"] + 1023:,} of {DEEP_TRIALS:,} trials')
        n = f['n88_count']
        print(f'  deep scan TEMP1=$88 (score corrupting) trials: ' +
              (f'{n:,}' if f['n88_exact'] else f'{n:,} to {n + 127:,}'))
    if v3:
        print(f'  timing check: {TCHECK[f["tcheck"]]}')
        print(f'  9-bit check: {NINE[f["nine"]]}')
        dg = f'sweep code V-?{f["crcv12"]:03X} (low 12 bits)'
    else:
        dg = f'sweep code V-{f["crcv"]:04X}'
    print(f'  behaviour name on screen: {behaviour_name(f)}')
    print(f'  machine: {"PAL" if f["pal"] else "NTSC"} {"XL/XE" if f["xl"] else "400/800"}; {dg}')
    print(f'  verdict screen: {VERDICTS[verdict_of(f)]}')
    return f

if __name__ == '__main__':
    if len(sys.argv) > 2 and sys.argv[1] == '--sweep':
        sweep(sys.argv[2], sys.argv[3:])
    elif len(sys.argv) > 2 and sys.argv[1] == '--code':
        try:
            f = code_report(''.join(sys.argv[2:]))
        except ValueError as e:
            sys.exit(f'code {" ".join(sys.argv[2:])}: {e}')
        sys.exit(0 if f['ok'] else 1)
    elif len(sys.argv) > 1 and sys.argv[1] == '--identify':
        v = [int(x, 16) for x in sys.argv[2:5]]
        cyc = tuple(int(x) for x in sys.argv[5:8]) if len(sys.argv) >= 8 else (42, 96, 221)
        identify(v, cyc)
    else:
        main()

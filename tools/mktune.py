#!/usr/bin/env python3
"""mktune.py OUT.inc: the music and pitch tables for pokeyreset.

Music: Tchaikovsky, 1812 Overture (1880): the coda, where the cannons fire. Over the cannons the
orchestra plays the first eight bars of A. Lvov's anthem "God Save the Tsar" (1833), in E flat.
Here it is played low, as a chiptune: the lead two octaves below the written melody, doubled an
octave higher, with the 11 cannon shots on the beats where they fall in a reference recording
(used for reference only, not included), then an E flat chord with bells; on a MATCH a low
explosion ends it. The other verdicts play the first two bars and the chord. The melody was checked against a
published score of the anthem. Chiptune arrangement for POKEY written for this program.

Voices (POKEY, AUDCTL = $50):
  LEAD  channels 1+2 joined, 1.79 MHz clock: 16-bit pitch, accurate; pure tone, envelope, vibrato
  HARM  channel 3, 64 kHz clock: chords as fast arpeggios (a new note every tick), or bells
  BASS  channel 4, 64 kHz clock: the bass; cannon shots and the closing explosion as noise
Time runs in ticks of 1/50 s on PAL and NTSC alike (on NTSC the player skips every sixth frame).
Pitch tables are made separately for the PAL and NTSC clocks.

Stream format, one per voice: pairs (ticks, note), ending with ticks = 0.
  LEAD: note = MIDI number, 0 = rest
  HARM: note < $80 = chord number (arpeggio), $80 + MIDI = bell, 0 = rest
  BASS: note = MIDI number, CANNON = cannon, DEEP = deep explosion, 0 = rest
"""
import sys

NTSC_CLK, PAL_CLK = 1789772.5, 1773447.0
CANNON = 0x7E
DEEP = 0x7D                  # bass: a deep explosion (noise, slow decay)
LEAD_LO, LEAD_HI = 33, 96    # MIDI range of the 16-bit table (the anthem is played low)
B8_LO, B8_HI = 47, 108       # MIDI range of the 8-bit (64 kHz) table

def hz(m): return 440.0 * 2 ** ((m - 69) / 12)
def f16(m, clk): return max(0, min(65535, round(clk / (2 * hz(m)) - 7)))
def f8(m, clk): return max(0, min(255, round(clk / 28 / (2 * hz(m)) - 1)))

N = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11}
def midi(s):
    """'C5', 'Bb4', 'F#3' -> MIDI number."""
    n = N[s[0]]; i = 1
    while s[i] in 'b#':
        n += -1 if s[i] == 'b' else 1; i += 1
    return n + 12 * (int(s[i:]) + 1)

# ---------------------------------------------------------------- the ending (key E flat)
Q = 24                       # ticks per beat (0.48 s; the reference recording is broader, 0.68 s)
# the anthem's first eight bars as in the score (key F), as (note, quarters); played in E flat
ANTHEM = [[('C5', 2), ('D5', 1), ('D5', 1)], [('C5', 1.5), ('A4', .5), ('F4', 2)],
          [('F5', 2), ('E5', 1), ('D5', 1)], [('C5', 2), ('D5', 2)],
          [('Bb4', 2), ('C5', 1), ('C5', 1)], [('A4', 1.5), ('A4', .5), ('A4', 1), ('B4', 1)],
          [('C5', 2), ('B4', 2)], [('A4', 4)]]
SHIFT = -2 - 24              # F -> E flat, two octaves down
ROOTS = ['Bb2', 'Eb3', 'Ab2', 'Bb2', 'C3', 'Eb3', 'G2', 'G2']   # bass note per anthem bar
# cannon shots as (bar, beat), both from 0, as in the recording; the 11th is on the chord after bar 8
CANNONS = [(0, 1), (1, 0), (2, 0), (2, 3), (3, 2), (4, 0), (4, 2), (5, 0), (6, 0), (7, 0)]
CHORDS = {}                  # unison "chords": the harmony voice doubles the lead an octave up
BELLS = ['Eb6', 'Bb5', 'G5', 'Eb5', 'Bb5', 'G5', 'Eb5', 'Bb4']

def unison(mn):
    name = f'u{mn}'
    if name not in CHORDS: CHORDS[name] = (mn, mn, mn)
    return 1 + list(CHORDS).index(name)
def b8(n):
    r = midi(n)
    while r < B8_LO: r += 12
    return r

def anthem(bars, q, shots):
    L, H, B = [], [], []
    for k, bi in enumerate(bars):
        for n, quarters in ANTHEM[bi]:
            mn = midi(n) + SHIFT
            L.append((round(quarters * q), mn))
            H.append((round(quarters * q), unison(mn + 12)))
        for beat in range(4):
            B.append((q, CANNON) if (k, beat) in shots else (q, b8(ROOTS[bi]) if beat % 2 == 0 else 0))
    return L, H, B

def final(q, shot=True):
    L = [(4 * q, midi('Eb2'))]
    H = [(q // 2, 0x80 + midi(n)) for n in BELLS]
    B = ([(2 * q, CANNON)] if shot else [(2 * q, b8('Eb3'))]) + [(2 * q, b8('Eb3'))]
    return L, H, B

def join(*parts):
    L, H, B = [], [], []
    for l, h, b in parts:
        L += l; H += h; B += b
    return L, H, B

def nm(x): return x if isinstance(x, int) else midi(x)

def total(ev): return sum(d for d, n in ev)

def pad(ev, ticks):
    if total(ev) < ticks: ev = ev + [(ticks - total(ev), 0)]
    return ev

def songs():
    boom = ([(80, 0)], [(80, 0)], [(80, DEEP)])                 # a low explosion to finish
    # LONG (MATCH): bars 1-8 with 10 cannons, the chord with the 11th and bells, a low explosion
    long_ = join(anthem(list(range(8)), Q, CANNONS), final(Q), boom)
    # STING (other verdicts, 5.8 s): bars 1-2 with their cannons and the chord with bells
    sting = join(anthem([0, 1], Q, [(0, 1), (1, 0)]), final(Q))
    out = {}
    for name, v in (('long', long_), ('sting', sting)):
        n = max(map(total, v)); out[name] = [pad(x, n) for x in v]
    # OOPS (emulator screen): a falling "wah-wah" on the lead only
    ol = [(10, midi('E5')), (10, midi('Eb5')), (10, midi('D5')), (40, midi('Db5'))]
    out['oops'] = [ol, [(total(ol), 0)], [(total(ol), 0)]]
    return out

def main():
    out = ['; generated by tools/mktune.py: music for pokeyreset (see the header of mktune.py)',
           f'TUNE_LEAD_LO = {LEAD_LO}', f'TUNE_B8_LO = {B8_LO}', f'TUNE_CANNON = {CANNON}', f'TUNE_DEEP = {DEEP}']
    S = songs()                  # first: it fills CHORDS
    for name, clk in (('ntsc', NTSC_CLK), ('pal', PAL_CLK)):
        t = [f16(m, clk) for m in range(LEAD_LO, LEAD_HI + 1)]
        out.append(f'f16lo_{name}: .byte ' + ','.join(str(v & 255) for v in t))
        out.append(f'f16hi_{name}: .byte ' + ','.join(str(v >> 8) for v in t))
        out.append(f'f8_{name}: .byte ' + ','.join(str(f8(m, clk)) for m in range(B8_LO, B8_HI + 1)))
    # vibrato depth per lead note: about 0.5% of the divider (a quarter of a semitone at the peak)
    out.append('vib16: .byte ' + ','.join(str(max(1, min(255, round(f16(m, NTSC_CLK) * 0.004))))
                                          for m in range(LEAD_LO, LEAD_HI + 1)))
    out.append('chord_a: .byte 0,' + ','.join(str(nm(CHORDS[c][0])) for c in list(CHORDS)))
    out.append('chord_b: .byte 0,' + ','.join(str(nm(CHORDS[c][1])) for c in list(CHORDS)))
    out.append('chord_c: .byte 0,' + ','.join(str(nm(CHORDS[c][2])) for c in list(CHORDS)))
    for name, voices in S.items():
        for vi, ev in enumerate(voices):
            for d, n in ev:
                assert 0 < d < 256
                if vi == 0 and n: assert LEAD_LO <= n <= LEAD_HI, n
                if vi == 2 and n and n not in (CANNON, DEEP): assert B8_LO <= n <= B8_HI, n
                if vi == 1 and n >= 0x80: assert B8_LO <= n - 0x80 <= B8_HI, n
            body = ','.join(f'{d},{n}' for d, n in ev) + ',0'
            out.append(f'song_{name}_{vi}: .byte {body}')
        out.append(f'; {name}: {total(voices[0])} ticks = {total(voices[0]) / 50:.1f} s')
    out.append('song_tab_lo: .byte ' + ','.join(f'<song_{n}_{v}' for n in S for v in range(3)))
    out.append('song_tab_hi: .byte ' + ','.join(f'>song_{n}_{v}' for n in S for v in range(3)))
    for i, n in enumerate(S):
        out.append(f'SONG_{n.upper()} = {i}')
    open(sys.argv[1], 'w').write('\n'.join(out) + '\n')
    print(f'wrote {sys.argv[1]}: ' + ', '.join(f'{n} {total(v[0]) / 50:.1f} s' for n, v in S.items()))

if __name__ == '__main__':
    main()

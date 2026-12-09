#!/usr/bin/env python3
"""mktune.py OUT.inc: the music and pitch tables for pokeyreset.

Music: Tchaikovsky, 1812 Overture (1880): the hymn the brass play in the finale (A. Lvov's
anthem, 1833), with bells and cannons. Chiptune arrangement for POKEY written for this program
from the public-domain melody; harmony, bass pattern, bells, cannons and coda are our own.

Voices (POKEY, AUDCTL = $50):
  LEAD  channels 1+2 joined, 1.79 MHz clock: 16-bit pitch, accurate; pure tone, envelope, vibrato
  HARM  channel 3, 64 kHz clock: chords as fast arpeggios (a new note every tick), or bells
  BASS  channel 4, 64 kHz clock: bouncing octave bass; cannon shots as noise bursts
Time runs in ticks of 1/50 s on PAL and NTSC alike (on NTSC the player skips every sixth frame).
Pitch tables are made separately for the PAL and NTSC clocks.

Stream format, one per voice: pairs (ticks, note), ending with ticks = 0.
  LEAD: note = MIDI number, 0 = rest
  HARM: note < $80 = chord number (arpeggio), $80 + MIDI = bell, 0 = rest
  BASS: note = MIDI number, CANNON = cannon, 0 = rest
"""
import sys

NTSC_CLK, PAL_CLK = 1789772.5, 1773447.0
Q = 14                       # ticks per quarter note (0.28 s: a brisk hymn)
CANNON = 0x7E
LEAD_LO, LEAD_HI = 55, 96    # MIDI range of the 16-bit table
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

# ---------------------------------------------------------------- the hymn (melody as in the score, key F)
# (note, quarters). Bars 1-8 of the anthem; then our own coda on the tonic.
HYMN = [('C5', 2), ('D5', 1), ('D5', 1), ('C5', 1.5), ('A4', .5), ('F4', 2),
        ('F5', 2), ('E5', 1), ('D5', 1), ('C5', 2), ('D5', 2),
        ('Bb4', 2), ('C5', 1), ('C5', 1), ('A4', 2), ('A4', 1), ('B4', 1),
        ('C5', 2), ('B4', 2), ('A4', 4)]
CODA = [('C5', 1), ('F5', 3), ('F5', 4)]
# chords, one per half bar (beats in quarters), from the score's inner voices and bass
CHORDS = {'F': ('F4', 'A4', 'C5'), 'Bb': ('F4', 'Bb4', 'D5'), 'C7': ('E4', 'Bb4', 'C5'),
          'D': ('F#4', 'A4', 'D5'), 'Gm': ('G4', 'Bb4', 'D5'), 'C': ('E4', 'G4', 'C5'),
          'G7': ('F4', 'B4', 'D5'), 'Am': ('E4', 'A4', 'C5'), 'E': ('E4', 'G#4', 'B4'),
          'A': ('E4', 'A4', 'C#5')}
CHORD_ORDER = list(CHORDS)
HARMONY = [('F', 2), ('Bb', 2), ('F', 2), ('F', 2), ('Bb', 2), ('C7', 2), ('F', 2), ('D', 2),
           ('Gm', 2), ('C', 2), ('F', 3), ('G7', 1), ('Am', 2), ('E', 2), ('A', 4)]
BASSLINE = [('F3', 2), ('F3', 2), ('F3', 2), ('F3', 2), ('Bb2', 2), ('D3', 1), ('F3', 1),
            ('F3', 2), ('F#3', 2), ('G3', 2), ('E3', 2), ('F3', 3), ('D3', 1), ('E3', 2), ('E3', 2),
            ('A2', 4)]
# cannons: (quarter position from the start) where the score has accents, and in the coda
CANNONS_HYMN = [12, 14, 26]

def lead(notes):
    ev = []
    for n, q in notes:
        ev.append((round(q * Q), midi(n)))
    return ev

def harm(chords):
    ev = []
    for c, q in chords:                       # an arpeggio re-struck on every beat
        for _ in range(int(q)):
            ev.append((Q, 1 + CHORD_ORDER.index(c)))
    return ev

def bells(notes, each):
    return [(each, 0x80 + midi(n)) for n in notes]

def bass(line, cannons_at, start=0):
    """Octave-bouncing eighths; a cannon replaces the eighth at each cannon position."""
    ev, t = [], start
    for n, q in line:
        m = midi(n)
        while m < B8_LO: m += 12
        for i in range(int(q * 2)):
            at = t + i / 2
            if at in cannons_at:
                ev.append((Q // 2, CANNON))
            else:
                ev.append((Q // 2, m if i % 2 == 0 else m + 12))
        t += q
    return ev

def total(ev): return sum(d for d, n in ev)

def pad(ev, ticks):
    if total(ev) < ticks: ev = ev + [(ticks - total(ev), 0)]
    return ev

def songs():
    # LONG: hymn bars 1-8, then the coda: bells cascade, cannons, final chord
    l = lead(HYMN + CODA)
    h = harm(HARMONY) + bells(['C7', 'A6', 'F6', 'C6', 'A6', 'F6', 'C6', 'A5'], Q // 2) \
        + bells(['F6'], Q * 2) + [(Q * 2, 1 + CHORD_ORDER.index('F'))]
    b = bass(BASSLINE, CANNONS_HYMN) + [(Q, CANNON), (Q, midi('F3')), (Q, CANNON), (Q, midi('C3')),
                                        (Q, CANNON), (Q, CANNON), (Q * 2, midi('F3'))]
    n = max(map(total, (l, h, b)))
    long_ = [pad(l, n), pad(h, n), pad(b, n)]
    # STING (about 3.4 s): the first two bars and a short coda
    sl = lead(HYMN[:6] + [('C5', 1), ('F5', 3)])
    sh = harm(HARMONY[:4]) + bells(['C7', 'A6', 'F6', 'C6'], Q // 2) + bells(['F6'], Q * 2)
    sb = bass(BASSLINE[:4], []) + [(Q, CANNON), (Q, midi('F3')), (Q * 2, CANNON)]
    n = max(map(total, (sl, sh, sb)))
    sting = [pad(sl, n), pad(sh, n), pad(sb, n)]
    # OOPS (emulator screen): a falling "wah-wah" on the lead only
    ol = [(10, midi('E5')), (10, midi('Eb5')), (10, midi('D5')), (40, midi('Db5'))]
    oops = [ol, [(total(ol), 0)], [(total(ol), 0)]]
    return {'long': long_, 'sting': sting, 'oops': oops}

def main():
    out = ['; generated by tools/mktune.py: music for pokeyreset (see the header of mktune.py)',
           f'TUNE_LEAD_LO = {LEAD_LO}', f'TUNE_B8_LO = {B8_LO}', f'TUNE_CANNON = {CANNON}']
    for name, clk in (('ntsc', NTSC_CLK), ('pal', PAL_CLK)):
        t = [f16(m, clk) for m in range(LEAD_LO, LEAD_HI + 1)]
        out.append(f'f16lo_{name}: .byte ' + ','.join(str(v & 255) for v in t))
        out.append(f'f16hi_{name}: .byte ' + ','.join(str(v >> 8) for v in t))
        out.append(f'f8_{name}: .byte ' + ','.join(str(f8(m, clk)) for m in range(B8_LO, B8_HI + 1)))
    # vibrato depth per lead note: about 0.5% of the divider (a quarter of a semitone at the peak)
    out.append('vib16: .byte ' + ','.join(str(max(1, min(255, round(f16(m, NTSC_CLK) * 0.004))))
                                          for m in range(LEAD_LO, LEAD_HI + 1)))
    out.append('chord_a: .byte 0,' + ','.join(str(midi(CHORDS[c][0])) for c in CHORD_ORDER))
    out.append('chord_b: .byte 0,' + ','.join(str(midi(CHORDS[c][1])) for c in CHORD_ORDER))
    out.append('chord_c: .byte 0,' + ','.join(str(midi(CHORDS[c][2])) for c in CHORD_ORDER))
    S = songs()
    for name, voices in S.items():
        for vi, ev in enumerate(voices):
            for d, n in ev:
                assert 0 < d < 256
                if vi == 0 and n: assert LEAD_LO <= n <= LEAD_HI, n
                if vi == 2 and n and n != CANNON: assert B8_LO <= n <= B8_HI, n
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

#!/usr/bin/env python3
"""mng2mp4.py IN.mng IN.wav OUT.mp4 START SECONDS ANCHOR_FRAME ANCHOR_TIME: an MP4 clip, with
sound, from a MAME recording (-mngwrite and -wavwrite, both from emulated time 0).

MAME writes frames as whole PNGs inside the MNG, but the MNG can be a few frames short of the
emulated time (frames are missing here and there), so the picture is tied to the sound by one
event: ANCHOR_FRAME is the MNG frame shown at ANCHOR_TIME seconds (for example the first frame of
the verdict screen, and the time tools/mame_check.lua logged for it). The frame rate is taken
from there to the end of the recording. The clip runs from START for SECONDS; ffmpeg (FFMPEG,
default "ffmpeg") encodes H.264 and AAC at 1280 x 960.
"""
import os, struct, subprocess, sys, tempfile, wave

mng, wav, out = sys.argv[1:4]
start, secs, af, at = float(sys.argv[4]), float(sys.argv[5]), int(sys.argv[6]), float(sys.argv[7])
ff = os.environ.get('FFMPEG', 'ffmpeg')
d = open(mng, 'rb').read()
if d[:8] != b'\x8aMNG\r\n\x1a\n':
    sys.exit('not an MNG file')
pos, pngs, cur = 8, [], None
while pos + 8 <= len(d):
    n, typ = struct.unpack('>I4s', d[pos:pos + 8])
    chunk = d[pos:pos + 12 + n]
    if typ == b'IHDR':
        cur = [b'\x89PNG\r\n\x1a\n', chunk]
    elif cur is not None:
        cur.append(chunk)
        if typ == b'IEND':
            pngs.append(b''.join(cur)); cur = None
    pos += 12 + n
w = wave.open(wav)
dur = w.getnframes() / w.getframerate()
fps = (len(pngs) - af) / (dur - at)
first, count = af + round((start - at) * fps), round(secs * fps)
with tempfile.TemporaryDirectory() as tmp:
    for i, p in enumerate(pngs[first:first + count]):
        open(os.path.join(tmp, f'f{i:05d}.png'), 'wb').write(p)
    subprocess.run([ff, '-y', '-loglevel', 'error', '-framerate', f'{fps:.4f}', '-i', os.path.join(tmp, 'f%05d.png'),
                    '-ss', f'{start:.3f}', '-t', f'{secs:.3f}', '-i', wav,
                    '-vf', 'scale=1280:960:flags=neighbor', '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '20',
                    '-c:a', 'aac', '-b:a', '160k', '-shortest', '-movflags', '+faststart', out], check=True)
print(f'wrote {out}: {count} frames at {fps:.3f} fps from {start:.2f} s, {secs:.1f} s with sound')

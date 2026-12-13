#!/usr/bin/env python3
"""Synthesises the soft study chime (14.3): two sine partials with a bell-like decay. Original, no samples.
Writes app/android/app/src/main/res/raw/ding.ogg and app/macos/Runner/ding.caf (via ffmpeg)."""
import math, struct, subprocess, wave, os, tempfile
RATE = 44100
def note(f, start, dur, amp, out):
    for i in range(int(dur * RATE)):
        t = i / RATE
        env = min(1.0, t / 0.006) * math.exp(-t * 5.5)
        v = amp * env * (math.sin(2 * math.pi * f * t) + 0.28 * math.sin(2 * math.pi * f * 2.76 * t) * math.exp(-t * 9))
        j = int(start * RATE) + i
        out[j] += v
total = 1.1
buf = [0.0] * int(total * RATE)
note(880.0, 0.0, 0.9, 0.22, buf)      # A5
note(1318.5, 0.11, 0.95, 0.16, buf)   # E6
peak = max(abs(x) for x in buf)
pcm = b''.join(struct.pack('<h', int(x / peak * 0.6 * 32767)) for x in buf)
root = os.path.join(os.path.dirname(__file__), '..', 'app')
tmp = os.path.join(tempfile.mkdtemp(), 'ding.wav')
with wave.open(tmp, 'wb') as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE); w.writeframes(pcm)
raw = os.path.join(root, 'android/app/src/main/res/raw'); os.makedirs(raw, exist_ok=True)
subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', tmp, '-c:a', 'libvorbis', '-q:a', '4', os.path.join(raw, 'ding.ogg')], check=True)
subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', tmp, '-c:a', 'pcm_s16be', '-f', 'caf', os.path.join(root, 'macos/Runner/ding.caf')], check=True)
print('ding written')

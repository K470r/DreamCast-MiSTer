#!/usr/bin/env python3
"""aica_tone.check.py <dir>: en audio.wav debe sonar un tono de 689 Hz (44100/64) en los dos canales."""
import math, os, struct, sys, wave
w = wave.open(os.path.join(sys.argv[1], 'audio.wav'))
n = w.getnframes(); rate = w.getframerate(); d = w.readframes(n)
s = struct.unpack('<%dh' % (2 * n), d)
L = s[0::2]; R = s[1::2]
def tone(x):
    x = x[len(x) // 2:]                                   # la segunda mitad: el tono ya arrancó
    if len(x) < 2048: return 0, 0
    peak = max(abs(v) for v in x)
    best = (0, 0)
    for f in range(100, 4000, 1):                         # Goertzel barriendo frecuencias, paso 1 Hz cerca del esperado
        if abs(f - 689) > 120 and f % 25: continue
        k = 2 * math.cos(2 * math.pi * f / rate); s1 = s2 = 0.0
        for v in x[:8192]: s0 = v + k * s1 - s2; s2, s1 = s1, s0
        p = s1 * s1 + s2 * s2 - k * s1 * s2
        if p > best[1]: best = (f, p)
    return best[0], peak
fl, pl = tone(L); fr, pr = tone(R)
print(f'izquierdo: {fl} Hz, pico {pl}; derecho: {fr} Hz, pico {pr}; {n} muestras a {rate} Hz')
ok = abs(fl - 689) <= 6 and abs(fr - 689) <= 6 and pl > 2000 and pr > 2000
print('AUDIO PASS' if ok else 'AUDIO FAIL'); sys.exit(0 if ok else 1)

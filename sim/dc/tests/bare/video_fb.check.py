#!/usr/bin/env python3
"""video_fb.check.py <dir de salida>: arma el cuadro que video_fb.c debe mostrar (el mismo patrón, pasado por RGB565 y
expandido como lo hace el PVR) y lo compara con el último cuadro capturado del conector."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'tools'))
import imgdiff, pngio
bars = [0xFFFFFF, 0xFFFF00, 0x00FFFF, 0x00FF00, 0xFF00FF, 0xFF0000, 0x0000FF, 0x000000]
def rgb565(r, g, b): return ((r >> 3) << 11) | ((g >> 2) << 5) | (b >> 3)
def pattern(x, y):
    if (x & 63) == 0 or (y & 63) == 0: return rgb565(128, 128, 128)
    if y < 320: c = bars[(x >> 7) & 7]; return rgb565(c >> 16, (c >> 8) & 255, c & 255)
    v = (x * 26165) >> 16
    return rgb565(v, v, v) if y < 400 else rgb565(v, 255 - v, ((y - 400) * 3) & 255)
def expand(p):   # aw2d px16 con RGB565
    r, g, b = p >> 11, (p >> 5) & 63, p & 31
    return bytes(((r << 3) | (r >> 2), (g << 2) | (g >> 4), (b << 3) | (b >> 2)))
img = b''.join(expand(pattern(x, y)) for y in range(480) for x in range(640))
out = sys.argv[1]
pngio.write(os.path.join(out, 'expected.png'), 640, 480, img)
ok = imgdiff.compare(os.path.join(out, 'frames', 'last.png'), (640, 480, img), 0, os.path.join(out, 'diff.png'))
print('VIDEO PASS' if ok else 'VIDEO FAIL'); sys.exit(0 if ok else 1)

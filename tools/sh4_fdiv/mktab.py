#!/usr/bin/env python3
# mktab.py > rtl/sh4/sh4_fdiv_tab.sv: the table of rtl/sh4/sh4_fdiv.sv, 512 words of 60 bits {c2, c1, c0}, a quadratic an entry.
#   entries   0-255: 1/x,     x = 1.m,               entry m[22:15]           (the divider's reciprocal)
#   entries 256-511: sqrt(x), x = 1.m (256-383) or 2 * 1.m (384-511), entry {odd, m[22:16]}
# Every entry is computed with the same integer arithmetic as the unit and checked for EVERY mantissa it covers, so the
# bounds that make the unit exact (sh4_fdiv.sv, "why it is exact") are proved here, not sampled:
#   1/x:     2^50 < Y * M < 2^50 + 2^25   (Y the 27-bit reciprocal, M the 24-bit mantissa), or M = 2^23, Y >= 2^27 - 4
#   sqrt(x): (H - 1)^2 < N < (H + 1)^2    (H the 25-bit root, N = x * 2^48)
# Needs numpy; a minute.
import sys
import numpy as np
F0, F1, F2 = 28, 20, 12          # fraction bits of c0, c1, c2 (c0 modulo 1; the signs of c1 and c2 come from the operation)
FD = 23                          # dx = m[15:0] * 2^-23
SQ = False

def unit(c0, c1, c2, d, one=False):
    """the unit's arithmetic: y as a 28-bit fraction, modulo 1 (rtl/sh4/sh4_fdiv.sv: T1, T2)"""
    s = (c1 << (FD + F2 - F1)) + c2 * d              # LSB 2^-35, 36 bits signed
    s >>= 9                                          # 27 bits signed, LSB 2^-26
    d4 = (d << 2) | (1 if one else 0)                # LSB 2^-25
    p = s * d4                                       # LSB 2^-51
    return (c0 + (p >> (51 - F0)))                   # LSB 2^-28 (not reduced, so that an overflow shows)

def fit(f, lo, hi):
    """quadratic through the Chebyshev points of [lo, hi) in dx units"""
    n = 3
    k = np.cos(np.pi * (2 * np.arange(n) + 1) / (2 * n))
    x = (lo + hi) / 2 + (hi - lo) / 2 * k
    return np.polyfit(x, f(x), 2)

out = []; margin = 1 << 60
for e in range(512):
    if e < 256:
        base = (e >> 1) << 16
        d = np.arange(32768, dtype=np.int64) + ((e & 1) << 15)
        M = (1 << 23) + base + d
        f = lambda x: 1.0 / (1.0 + base / 2**23 + x)
        # y28 such that Y = y28 >> 1 has 2^50 < Y * M < 2^50 + 2^25
        Ylo = (1 << 50) // M + 1
        Yhi = ((1 << 50) + (1 << 25) - 1) // M
        lo = Ylo * 2; hi = Yhi * 2 + 1
        sg = -1
    else:
        odd = (e >> 7) & 1
        base = (e & 127) << 16
        d = np.arange(65536, dtype=np.int64)
        M = (1 << 23) + base + d
        N = M << (25 + odd)
        r = np.sqrt(N.astype(np.float64)).astype(np.int64)
        r -= (r * r > N); r += ((r + 1) * (r + 1) <= N); assert ((r * r <= N) & ((r + 1) * (r + 1) > N)).all()
        # H may be r or, when the root is not exact, r + 1
        ex = r * r == N
        lo = r << 4; hi = ((r + 1 + (~ex)) << 4) - 1
        f = lambda x: np.sqrt((1.0 + base / 2**23 + x) * (1 + odd))
        sg = 1
    a2, a1, a0 = fit(f, d[0] / 2**23, (d[-1] + 1) / 2**23)
    best = None
    for q2 in sorted(range(int(a2 * 2**F2) - 2, int(a2 * 2**F2) + 3), key=lambda q: abs(q - a2 * 2**F2)):
        xm = (d[0] + d[-1]) / 2 / 2**23
        b1 = a1 + 2 * (a2 - q2 / 2**F2) * xm
        for q1 in range(int(np.floor(b1 * 2**F1)) - 2, int(np.floor(b1 * 2**F1)) + 4):
            if not (-(1 << F1) <= q1 < (1 << F1)) or (q1 < 0) != (sg < 0): continue
            if abs(q2) >= 1 << F2 or (q2 > 0) != (sg < 0): continue
            p = unit(0, q1, q2, d)
            A, B = lo - p, hi - p
            if e == 0: A, B = A[1:], B[1:]
            l, h = int(A.max()), int(B.min())
            if e == 0:                               # M = 2^23: 2^27 - 4 <= Y < 2^27
                p1 = int(unit(0, q1, q2, 0, True))
                l, h = max(l, (1 << 28) - 8 - p1), min(h, (1 << 28) - 1 - p1)
            if best is None or h - l > best[0]: best = (h - l, l, h, q1, q2)
    w, l, h, q1, q2 = best
    assert w >= 0, "entry %d: no c0 (%d)" % (e, w)
    margin = min(margin, w)
    c0 = (l + h) // 2
    out.append(((q2 & 0xfff) << 48) | ((q1 & 0xfffff) << 28) | (c0 & 0xfffffff))
print("""// sh4_fdiv_tab.sv: made by tools/sh4_fdiv/mktab.py (do not edit): the table of sh4_fdiv.sv, 3 M10K, its address registered
// (with ce: the word holds). In the source and not in a .hex file, so that no simulation can run without it.
`default_nettype none
module sh4_fdiv_tab (
	input  logic        clk,
	input  logic        ce,
	input  logic [8:0]  a,
	output logic [59:0] q           // {c2, c1, c0}
);
	(* ramstyle = "M10K" *) logic [59:0] tab [0:511];
	always_ff @(posedge clk) if (ce) q <= tab[a];
	initial begin""")
for i in range(0, 512, 4):
    print("\t\t" + " ".join("tab[%d] = 60'h%015x;" % (k, out[k]) for k in range(i, i + 4)))
print("""	end
endmodule
`default_nettype wire""")
print("narrowest c0 range: %d units of 2^-28" % margin, file=sys.stderr)

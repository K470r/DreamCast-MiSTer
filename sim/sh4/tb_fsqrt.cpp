// tb_fsqrt.cpp: FSQRT and FSRRA of sh4_fpu (DIVU) against the unit before the two-bit root (sh4_fpu_old) and against
// the PC's sqrtf in the games' mode (DAZ, FTZ, nearest), FSRRA against Flycast's 1.f / sqrtf(x). NaN results: the SH-4's
// 0x7fbfffff from both units; the reference's NaN counts as equal to any NaN.
// usage: tb [mant]  (mant: every mantissa for two exponents, plus every exponent with 4096 mantissas, plus specials)
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <xmmintrin.h>
#include "Vnew.h"
#include "Vold.h"
#include "verilated.h"
static Vnew *n; static Vold *o;
static uint32_t fb(float f) { uint32_t u; memcpy(&u, &f, 4); return u; }
static float bf(uint32_t u) { float f; memcpy(&f, &u, 4); return f; }
template <class T> static int run(T *t, int op, uint32_t b, uint32_t &res)
{
    t->op = op; t->b = b; t->a = 0; t->c = 0; t->i = 0; t->start = 1; t->go = 0; t->cancel = 0;
    int clk = 0;
    for (;;) {
        t->clk = 0; t->eval(); t->clk = 1; t->eval(); t->start = 0; clk++;
        if (t->done) break;
        if (clk > 200) { fprintf(stderr, "no result\n"); exit(2); }
    }
    res = t->res; return clk;
}
static bool isnan32(uint32_t u) { return (u & 0x7f800000) == 0x7f800000 && (u & 0x7fffff); }
static uint64_t cnt[2], dOld[2], dRef[2]; static int cN[2] = {0, 0}, cO[2] = {0, 0}, cNmin[2] = {999, 999};
static void test(int op, uint32_t x)
{
    int k = op == 4 ? 0 : 1;
    uint32_t rn, ro;
    int a = run(n, op, x, rn), b = run(o, op, x, ro);
    if (a > cN[k]) cN[k] = a; if (a < cNmin[k]) cNmin[k] = a; if (b > cO[k]) cO[k] = b;
    volatile float f = bf(x), r = sqrtf(f);
    uint32_t want = op == 4 ? fb(r) : fb(1.f / r);
    cnt[k]++;
    if (rn != ro) { if (dOld[k]++ < 10) printf("%s %08x: nueva %08x, antes %08x\n", k ? "fsrra" : "fsqrt", x, rn, ro); }
    bool eq = rn == want || (isnan32(rn) && isnan32(want));
    if (!eq) { if (dRef[k]++ < 10) printf("%s %08x: nueva %08x, referencia %08x\n", k ? "fsrra" : "fsqrt", x, rn, want); }
}
int main(int argc, char **argv)
{
    Verilated::commandArgs(argc, argv);
    _mm_setcsr(_mm_getcsr() | 0x8040);      // FTZ, DAZ; nearest
    n = new Vnew; o = new Vold;
    n->rst = 1; o->rst = 1; for (int i = 0; i < 4; i++) { n->clk = 0; n->eval(); n->clk = 1; n->eval(); o->clk = 0; o->eval(); o->clk = 1; o->eval(); }
    n->rst = 0; o->rst = 0; n->rz = 0; o->rz = 0;
    static const uint32_t sp[] = { 0, 0x80000000, 0x7f800000, 0xff800000, 0x7fc00000, 0x7fbfffff, 0xffffffff, 0x00000001,
        0x807fffff, 0x007fffff, 0x00800000, 0x80800000, 0x7f7fffff, 0xff7fffff, 0x3f800000, 0xbf800000, 0x40800000 };
    for (uint32_t x : sp) { test(4, x); test(10, x); }
    // every exponent, both signs, 4096 mantissas each (the first and last 64 and the rest spread)
    for (uint32_t s = 0; s < 2; s++) for (uint32_t e = 0; e < 256; e++) for (uint32_t m = 0; m < 4096; m++) {
        uint32_t mm = m < 64 ? m : m >= 4032 ? 0x7fffff - (4095 - m) : (m * 2047u) & 0x7fffff;
        uint32_t x = s << 31 | e << 23 | mm; test(4, x); test(10, x);
    }
    // every mantissa of an odd and an even exponent (the root depends only on the mantissa and the exponent's parity)
    for (uint32_t e = 126; e <= 127; e++) for (uint32_t m = 0; m < (1u << 23); m++) {
        uint32_t x = e << 23 | m; test(4, x); if ((m & 7) == 0) test(10, x);
    }
    for (int k = 0; k < 2; k++)
        printf("%s: %llu pruebas, %llu distintas de antes, %llu distintas de la referencia; relojes desde start %d a %d (antes %d)\n",
               k ? "fsrra" : "fsqrt", (unsigned long long)cnt[k], (unsigned long long)dOld[k], (unsigned long long)dRef[k], cNmin[k], cN[k], cO[k]);
    return dOld[0] || dOld[1] || dRef[0] || dRef[1];
}

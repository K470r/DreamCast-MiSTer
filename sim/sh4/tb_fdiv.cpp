// tb_fdiv.cpp: sh4_fdiv (the table and multiplier divider, rtl/sh4/sh4_fdiv.sv) against the unit it replaces (sh4_fpu with
// DIVU) and against the PC's SSE arithmetic in the games' mode (DAZ, FTZ), to nearest and toward zero; FSRRA against
// Flycast's 1.f / sqrtf(x). Any difference in any bit counts.
// Roots: every mantissa of an odd and an even exponent, every exponent with 4096 mantissas, both signs, the specials.
// Division: every divisor mantissa (2^23) with the dividends where an error would show first (the quotient just above and
// below 1, next to 2, and next to a midpoint or a representable number), and at random; every pair of special values.
// usage: tb_fdiv part parts [step]   (part 0 to parts - 1 of the mantissas; step: only one mantissa in step)
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <xmmintrin.h>
#include "Vnew.h"
#include "Vold.h"
#include "verilated.h"
static Vnew *n; static Vold *o;
static uint32_t fb(float f) { uint32_t u; memcpy(&u, &f, 4); return u; }
static float bf(uint32_t u) { float f; memcpy(&f, &u, 4); return f; }
static uint64_t rs_ = 0x9e3779b97f4a7c15ull;
static uint64_t rnd() { rs_ ^= rs_ << 13; rs_ ^= rs_ >> 7; rs_ ^= rs_ << 17; return rs_; }
template <class T> static int run(T *t, int op, uint32_t a, uint32_t b, int rz, int go, uint32_t &res)
{
    t->op = op; t->b = b; t->a = a; t->rz = rz; t->start = 1; t->go = 0; t->cancel = 0;
    if (go) { t->start = 0; t->clk = 0; t->eval(); t->clk = 1; t->eval(); t->start = 1; t->go = 1; }   // latched a clock before
    int clk = 0;
    for (;;) {
        t->clk = 0; t->eval(); t->clk = 1; t->eval();
        if (!clk) { t->start = 0; t->go = 0; t->a = 0x12345678; t->b = 0x9abcdef0; t->rz = !rz; t->op = 3; }   // gone after the start
        clk++;
        if (t->done) break;
        if (clk > 200) { fprintf(stderr, "no result\n"); exit(2); }
    }
    res = t->res; return clk;
}
static bool isnan32(uint32_t u) { return (u & 0x7f800000) == 0x7f800000 && (u & 0x7fffff); }
static uint64_t cnt[3], dOld[3], dRef[3]; static int cN[3][2], cO[3][2]; static bool diffold = true;
static const char *nm[3] = { "fdiv", "fsqrt", "fsrra" };
static void test(int op, uint32_t a, uint32_t b, int rz, bool old = true)
{
    int k = op == 3 ? 0 : op == 4 ? 1 : 2, go = rnd() & 1;
    uint32_t rn, ro; int c = run(n, op, a, b, rz, go, rn);
    if (!cN[k][go]) cN[k][go] = c; else if (c != cN[k][go]) { printf("%s: %d relojes y %d\n", nm[k], c, cN[k][go]); exit(1); }
    _mm_setcsr((_mm_getcsr() & ~0x6000u) | (rz ? 0x6000 : 0));
    volatile float fa = bf(a), f = bf(b), r, one = 1.f;
    if (op == 3) r = f / fa; else { r = sqrtf(f); if (op == 10) r = one / r; }
    uint32_t want = fb(r);
    _mm_setcsr(_mm_getcsr() & ~0x6000u);
    cnt[k]++;
    if (old) {
        cO[k][go] = run(o, op, a, b, rz, go, ro);
        if (rn != ro && dOld[k]++ < 10) printf("%s a %08x b %08x rz %d: nueva %08x, antes %08x\n", nm[k], a, b, rz, rn, ro);
    }
    bool eq = isnan32(want) ? rn == 0x7fbfffff : rn == want;
    if (!eq && dRef[k]++ < 10) printf("%s a %08x b %08x rz %d: nueva %08x, referencia %08x\n", nm[k], a, b, rz, rn, want);
}
int main(int argc, char **argv)
{
    Verilated::commandArgs(argc, argv);
    uint32_t part = argc > 1 ? atoi(argv[1]) : 0, parts = argc > 2 ? atoi(argv[2]) : 1, step = argc > 3 ? atoi(argv[3]) : 1;
    uint32_t q = parts * step, p0 = part * step;
    rs_ += part * 0x1234567ull;
    _mm_setcsr(_mm_getcsr() | 0x8040);      // FTZ, DAZ
    n = new Vnew; o = new Vold;
    n->rst = 1; o->rst = 1; for (int i = 0; i < 4; i++) { n->clk = 0; n->eval(); n->clk = 1; n->eval(); o->clk = 0; o->eval(); o->clk = 1; o->eval(); }
    n->rst = 0; o->rst = 0;
    static const uint32_t sp[] = { 0, 0x80000000, 0x7f800000, 0xff800000, 0x7fc00000, 0x7fbfffff, 0xffffffff, 0x7f800001, 0x00000001,
        0x807fffff, 0x007fffff, 0x00800000, 0x80800000, 0x00800001, 0x7f7fffff, 0xff7fffff, 0x3f800000, 0xbf800000, 0x40800000,
        0x3f7fffff, 0x3f800001, 0x3fffffff, 0x40000000, 0x40490fdb, 0xc2f6e979, 0x00ffffff, 0x01000000, 0x7f000000, 0x7effffff };
    for (int rz = 0; rz < 2; rz++) {
        for (uint32_t x : sp) { test(4, 0, x, rz); test(10, 0, x, rz); for (uint32_t y : sp) test(3, x, y, rz); }
        // roots
        for (uint32_t s = 0; s < 2; s++) for (uint32_t e = 0; e < 256; e++) for (uint32_t m = p0; m < 4096; m += q) {
            uint32_t mm = m < 64 ? m : m >= 4032 ? 0x7fffff - (4095 - m) : (m * 2047u) & 0x7fffff;
            uint32_t x = s << 31 | e << 23 | mm; test(4, 0, x, rz); test(10, 0, x, rz);
        }
        for (uint32_t e = 126; e <= 127; e++) for (uint32_t m = p0; m < (1u << 23); m += q) {
            uint32_t x = e << 23 | m; bool old = (m / q & 7) == 0;
            test(4, 0, x, rz, old); test(10, 0, x, rz, old);
        }
        // every divisor: exponents 127 unless the random ones
        for (uint32_t m = p0; m < (1u << 23); m += q) {
            uint32_t a = 0x3f800000 | m; uint64_t M = 0x800000 | m;
            uint32_t d[10]; int k = 0;
            d[k++] = 0x3f800000; d[k++] = 0x3fffffff;                                   // the ends
            d[k++] = a; d[k++] = m ? a - 1 : 0x3fffffff; d[k++] = m < 0x7fffff ? a + 1 : 0x3f800000;   // a quotient next to 1
            for (int i = 0; i < 4; i++) {                                               // next to a midpoint (i 0, 1) or a number (2, 3)
                uint64_t h = (1u << 24) | (rnd() & 0xffffff); h = i < 2 ? h | 1 : h & ~1ull;
                uint64_t N = h * M; int sh = N >> 48 ? 25 : 24;                         // the dividend nearest h * M / 2^sh
                uint64_t B = (N >> sh) + (i & 1); if (B < 0x800000) B = 0x800000; if (B > 0xffffff) B = 0xffffff;
                d[k++] = 0x3f800000 | (B & 0x7fffff);
            }
            d[k++] = 0x3f800000 | (rnd() & 0x7fffff);
            for (int i = 0; i < k; i++) test(3, a, d[i], rz, (m / q & 7) == 0 || i == 9);
            uint64_t r = rnd(); test(3, (uint32_t)r, r >> 32, rz, (m / q & 1) == 0);    // any two words
        }
    }
    int bad = 0;
    for (int k = 0; k < 3; k++) {
        printf("%s: %llu pruebas, %llu distintas de antes, %llu distintas de la referencia; relojes de go a done %d (antes %d), desde start %d (antes %d)\n",
               nm[k], (unsigned long long)cnt[k], (unsigned long long)dOld[k], (unsigned long long)dRef[k], cN[k][1], cO[k][1], cN[k][0], cO[k][0]);
        bad |= dOld[k] || dRef[k];
    }
    return bad;
}

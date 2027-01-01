// tb_fadd.cpp: the main unit of sh4_fpu (not DIVU) against the same unit before the 3-clock addition (sh4_fpu_old):
// FADD, FSUB, FMUL, FMAC, FLOAT, FTRC, FCMP/EQ and FCMP/GT give the same result and T, started by start and by go, in
// round to nearest and round toward zero; FADD and FSUB also against the PC's SSE addition in the same mode (DAZ, FTZ;
// a NaN equals any NaN). Operands: mostly near each other, every exponent difference, specials now and then.
// usage: tb [n per operation]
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
static uint64_t rs = 88172645463325252ull;
static uint32_t rnd() { rs ^= rs << 13; rs ^= rs >> 7; rs ^= rs << 17; return (uint32_t)rs; }
static uint32_t fb(float f) { uint32_t u; memcpy(&u, &f, 4); return u; }
static float bf(uint32_t u) { float f; memcpy(&f, &u, 4); return f; }
static uint32_t operand(uint32_t near)
{
    switch (rnd() % 16) {
    case 0: { static const uint32_t sp[] = { 0, 0x80000000, 0x7f800000, 0xff800000, 0x7fc00000, 0x7fbfffff, 0x00000001,
              0x807fffff, 0x00800000, 0x80800000, 0x7f7fffff, 0xff7fffff, 0x3f800000, 0xbf800000 }; return sp[rnd() % 14]; }
    case 1: return rnd();
    case 2: return (near & 0xff800000) | (rnd() & 0x7fffff);                       // same exponent: cancellation
    case 3: return near ^ (rnd() & 7);                                            // a few ulps away
    case 4: return near ^ 0x80000000 ^ (rnd() & 3);                               // the opposite, nearly
    case 5: { int e = (int)((near >> 23) & 0xff) - (int)(rnd() % 60); if (e < 1) e = 1;  // every exponent difference
              return (rnd() & 0x80000000) | ((uint32_t)e << 23) | (rnd() & 0x7fffff); }
    case 6: return (rnd() & 0x80000000) | ((uint32_t)(1 + rnd() % 30) << 23) | (rnd() & 0x7fffff);   // tiny
    case 7: return (rnd() & 0x80000000) | ((uint32_t)(225 + rnd() % 30) << 23) | (rnd() & 0x7fffff); // huge
    default: return (rnd() & 0x80000000) | ((uint32_t)(100 + rnd() % 56) << 23) | (rnd() & 0x7fffff);
    }
}
template <class T> static void tick(T *t) { t->clk = 0; t->eval(); t->clk = 1; t->eval(); }
template <class T> static int run(T *t, int op, uint32_t a, uint32_t b, uint32_t c, uint32_t i, bool rz, bool go, uint32_t &res, int &tt)
{
    t->op = op; t->a = a; t->b = b; t->c = c; t->i = i; t->rz = rz; t->cancel = 0; t->byp_a = 0; t->byp_b = 0; t->byp_c = 0;
    if (go) { t->start = 0; t->go = 0; tick(t); }
    t->start = 1; t->go = go;
    int clk = 0;
    for (;;) { tick(t); t->start = 0; t->go = 0; clk++; if (t->done) break; if (clk > 100) { fprintf(stderr, "no result\n"); exit(2); } }
    res = t->res; tt = t->t; return clk;
}
static bool isnan32(uint32_t u) { return (u & 0x7f800000) == 0x7f800000 && (u & 0x7fffff); }
int main(int argc, char **argv)
{
    long N = argc > 1 ? atol(argv[1]) : 2000000;
    n = new Vnew; o = new Vold;
    n->rst = 1; o->rst = 1; for (int k = 0; k < 4; k++) { tick(n); tick(o); } n->rst = 0; o->rst = 0;
    static const char *nm[] = { "fadd", "fsub", "fmul", "", "", "fmac", "float", "ftrc", "fcmp/eq", "fcmp/gt" };
    int ops[] = { 0, 1, 2, 5, 6, 7, 8, 9 };
    int bad = 0;
    for (int rz = 0; rz < 2; rz++) {
        _mm_setcsr((_mm_getcsr() & ~0x6000) | 0x8040 | (rz ? 0x6000 : 0));   // FTZ, DAZ; nearest or toward zero
        for (int op : ops) {
            long dOld = 0, dRef = 0; int cmin[2] = {99, 99}, cmax[2] = {0, 0}, omax[2] = {0, 0};
            long cnt = (op <= 1) ? N : N / 4;
            for (long k = 0; k < cnt; k++) {
                uint32_t a = operand(0x3f800000 ^ (rnd() & 0x80ffffff)), b = operand(a), c = operand(b), i = rnd();
                bool go = rnd() & 1;
                uint32_t rn, ro; int tn, to;
                int cn = run(n, op, a, b, c, i, rz, go, rn, tn), co = run(o, op, a, b, c, i, rz, go, ro, to);
                if (cn < cmin[go]) cmin[go] = cn; if (cn > cmax[go]) cmax[go] = cn; if (co > omax[go]) omax[go] = co;
                bool cmp = op >= 8;
                if ((cmp ? tn != to : rn != ro)) { if (dOld++ < 5) printf("%s rz%d %08x %08x %08x: nueva %08x/%d antes %08x/%d\n", nm[op], rz, a, b, c, rn, tn, ro, to); }
                if (op <= 1) {
                    volatile float fa = bf(a), fb_ = bf(b), r = op == 0 ? fb_ + fa : fb_ - fa;
                    uint32_t want = fb(r);
                    if (!(rn == want || (isnan32(rn) && isnan32(want)))) { if (dRef++ < 5) printf("%s rz%d %08x %08x: nueva %08x referencia %08x\n", nm[op], rz, a, b, rn, want); }
                }
            }
            printf("%-8s %s: %ld pruebas, %ld distintas de antes, %ld distintas de la referencia; relojes con start %d-%d (antes hasta %d), con go %d-%d (antes hasta %d)\n",
                   nm[op], rz ? "hacia cero" : "al par    ", cnt, dOld, op <= 1 ? dRef : 0L, cmin[0], cmax[0], omax[0], cmin[1], cmax[1], omax[1]);
            if (dOld || dRef) bad = 1;
        }
    }
    return bad;
}

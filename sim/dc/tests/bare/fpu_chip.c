// fpu_chip.c: FIPR, FTRV, FSRRA y FSCA en la CPU completa (tubería, registros y caché) contra el modelo del chip de skmp
// (sim/sh4/ref/skmp_fpu/sh4_fpu_approx.h, MIT: medido en una Dreamcast, bit a bit), que corre aquí mismo en enteros.
//   FIPR y FTRV: iguales bit a bit.
//   FSRRA y FSCA: el core las aproxima de otra forma (docs/sh4zam.md); se exige la cota de hoy (3 ulp y 2^-21) y se
//   escribe cuántas salen iguales, para que se note si cambian.
#include "dc_test.h"

#include <stdint.h>

void *memcpy(void *d, const void *s, __SIZE_TYPE__ n) { char *a = d; const char *b = s; while (n--) *a++ = *b++; return d; }
#include "../../../sh4/ref/skmp_fpu/sh4_fpu_approx.h"
static u32 rs = 0x9E3779B9;
static u32 rnd(void) { rs ^= rs << 13; rs ^= rs >> 17; rs ^= rs << 5; return rs; }
// un número de exponente cercano a 1 (se cancelan y se alinean), a veces cero, infinito o NaN
static u32 num(int esp) { u32 r = rnd(), k = rnd() & 63; if (esp && k == 0) return r & 0x80000000; if (esp && k == 1) return 0x7F800000 | (r & 0x80000000); if (esp && k == 2) return 0x7FC00000; return (r & 0x807FFFFF) | ((120 + ((r >> 23) & 15)) << 23); }
static void dec(u32 v) { char b[12]; int i = 11; b[i] = 0; do { b[--i] = '0' + v % 10; v /= 10; } while (v); dc_puts(b + i); }
static int ulp(u32 a, u32 b) { int x = (a >> 31) ? -(int)(a & 0x7fffffff) : (int)a, y = (b >> 31) ? -(int)(b & 0x7fffffff) : (int)b; return x > y ? x - y : y - x; }
static void rep(const char *n, u32 ig, u32 tot, u32 mal) { dc_puts(mal ? "FAIL " : "ok   "); dc_puts(n); dc_puts(" iguales "); dec(ig); dc_puts(" de "); dec(tot); dc_puts(" fuera de cota "); dec(mal); dc_putc('\n'); if (mal) dc_fails++; }
static int avisos;
// los primeros que no salen: operando (o índice), lo que dio y lo del chip
static void mal_(const char *n, u32 x, u32 g, u32 w) { if (avisos++ < 12) { dc_puts("  "); dc_puts(n); dc_putc(' '); dc_hex(x); dc_puts(" dio "); dc_hex(g); dc_puts(" chip "); dc_hex(w); dc_putc('\n'); } }
static void fpscr(u32 v) { asm volatile("lds %0, fpscr" : : "r"(v)); }
static u32 fipr(const uint32_t *m, const uint32_t *n)
{
	register u32 r asm("r0"); const uint32_t *a = m, *b = n;
	asm volatile("fmov.s @%1+, fr0\n\tfmov.s @%1+, fr1\n\tfmov.s @%1+, fr2\n\tfmov.s @%1+, fr3\n\tfmov.s @%2+, fr4\n\tfmov.s @%2+, fr5\n\tfmov.s @%2+, fr6\n\tfmov.s @%2+, fr7\n\t"
		"fipr fv0, fv4\n\tflds fr7, fpul\n\tsts fpul, %0" : "=r"(r), "+r"(a), "+r"(b) : : "fr0", "fr1", "fr2", "fr3", "fr4", "fr5", "fr6", "fr7", "fpul", "memory");
	return r;
}
static void ftrv(const uint32_t *x, uint32_t *v)
{
	uint32_t *p = v;
	asm volatile("frchg\n\t"
		"fmov.s @%0+, fr0\n\tfmov.s @%0+, fr1\n\tfmov.s @%0+, fr2\n\tfmov.s @%0+, fr3\n\tfmov.s @%0+, fr4\n\tfmov.s @%0+, fr5\n\tfmov.s @%0+, fr6\n\tfmov.s @%0+, fr7\n\t"
		"fmov.s @%0+, fr8\n\tfmov.s @%0+, fr9\n\tfmov.s @%0+, fr10\n\tfmov.s @%0+, fr11\n\tfmov.s @%0+, fr12\n\tfmov.s @%0+, fr13\n\tfmov.s @%0+, fr14\n\tfmov.s @%0+, fr15\n\tfrchg\n\t"
		"fmov.s @%1+, fr0\n\tfmov.s @%1+, fr1\n\tfmov.s @%1+, fr2\n\tfmov.s @%1+, fr3\n\tftrv xmtrx, fv0\n\t"
		"fmov.s fr3, @-%1\n\tfmov.s fr2, @-%1\n\tfmov.s fr1, @-%1\n\tfmov.s fr0, @-%1" : "+r"(x), "+r"(p) : : "fr0", "fr1", "fr2", "fr3", "memory");
}
static u32 fsrra(u32 x) { asm volatile("lds %0, fpul\n\tfsts fpul, fr0\n\tfsrra fr0\n\tflds fr0, fpul\n\tsts fpul, %0" : "+r"(x) : : "fr0", "fpul"); return x; }
static void fsca(u32 a, u32 *s, u32 *c) { u32 x, y; asm volatile("lds %2, fpul\n\tfsca fpul, dr2\n\tflds fr2, fpul\n\tsts fpul, %0\n\tflds fr3, fpul\n\tsts fpul, %1" : "=&r"(x), "=&r"(y) : "r"(a) : "fr2", "fr3", "fpul"); *s = x; *c = y; }
int main(void)
{
	for (int rz = 0; rz < 2; rz++)
	{
		u32 ig = 0, mal = 0, n = 0;
		dc_puts(rz ? "redondeo hacia cero\n" : "redondeo al par\n");
		for (int k = 0; k < 100; k++) { uint32_t m[4], v[4]; for (int j = 0; j < 4; j++) { m[j] = num(k > 50); v[j] = num(k > 50); }
			fpscr(0x00040000 | rz); u32 g = fipr(m, v), w = sh4_fipr(m, v, rz); n++; if (g == w) ig++; else { mal++; mal_("fipr", k, g, w); } }
		rep("fipr", ig, n, mal); ig = mal = n = 0;
		for (int k = 0; k < 40; k++) { uint32_t x[16], v[4], w[4]; for (int j = 0; j < 16; j++) x[j] = num(k > 20); for (int j = 0; j < 4; j++) w[j] = v[j] = num(k > 20);
			fpscr(0x00040000 | rz); ftrv(x, v); sh4_ftrv(x, w, rz); for (int j = 0; j < 4; j++) { n++; if (v[j] == w[j]) ig++; else { mal++; mal_("ftrv", k * 4 + j, v[j], w[j]); } } }
		rep("ftrv", ig, n, mal); ig = mal = n = 0;
		static const u32 esp[] = { 0, 0x80000000, 0x7F800000, 0xFF800000, 0x7FC00000, 0xBF800000, 0x3F800000, 0x40800000, 0x00800000, 0x7F7FFFFF };
		for (int k = 0; k < 100; k++) { u32 x = k < 10 ? esp[k] : (rnd() & 0x7FFFFF) | ((1 + rnd() % 254) << 23);
			fpscr(0x00040000 | rz); u32 g = fsrra(x), w = sh4_fsrra(x, rz); n++; if (g == w) ig++; else if (k < 6 || ulp(g, w) > 3) { mal++; mal_("fsrra", x, g, w); } }
		rep("fsrra", ig, n, mal); ig = mal = n = 0;
		for (u32 a = 0; a < 0x10000; a += 1511) { u32 s, c; uint32_t ws, wc; fpscr(0x00040000 | rz); fsca(a, &s, &c); sh4_fsca(a, rz, &ws, &wc);
			for (int j = 0; j < 2; j++) { union { u32 u; float f; } g, w; g.u = j ? c : s; w.u = j ? wc : ws; n++; float d = g.f - w.f; if (d < 0) d = -d; if (g.u == w.u) ig++; else if (d > 4.76837158e-7f) mal++; } }
		rep("fsca", ig, n, mal);
	}
	return 0;
}

// dcrun.cpp: corredor de las pruebas de sh4zam y las llamadas de sistema que newlib pide, sin sistema operativo
#include <stdint.h>
#include <stddef.h>
#include <sys/time.h>
#include <sys/stat.h>
#include <errno.h>
extern "C" {
#include "dc_test.h"
}
#include "dcrun.h"
#ifndef DCRUN_FIRST
#define DCRUN_FIRST 0           // -DDCRUN_FIRST=n -DDCRUN_LAST=m: solo los casos n a m (para repartir una suite larga)
#endif
#ifndef DCRUN_LAST
#define DCRUN_LAST 9999
#endif
uint32_t dcrun_seed = 123456789u;
unsigned dcrun_checks;
static unsigned n_case, n_ok, n_bad, n_skip, c_checks, c_t0;
static const char *c_name;
// TMU1 corriendo libre a Pphi/4: tiempo aproximado de cada caso
static void tmu_on(void) { REG8(0xFFD80004) &= ~2; REG32(0xFFD80014) = 0xFFFFFFFF; REG32(0xFFD80018) = 0xFFFFFFFF; REG16(0xFFD8001C) = 0; REG8(0xFFD80004) |= 2; }
static uint32_t tmu(void) { return ~REG32(0xFFD80018); }
void dcrun_puts(const char *s) { dc_puts(s); }
void dcrun_dec(unsigned v) { char b[12]; int i = 11; b[i] = 0; do { b[--i] = '0' + v % 10; v /= 10; } while (v); dc_puts(b + i); }
static void where(const char *f, int l) { const char *b = f; for (const char *p = f; *p; p++) if (*p == '/') b = p + 1; dc_puts(b); dc_puts(":"); dcrun_dec(l); }
static void hexf(const char *n, float v) { union { float f; uint32_t u; } x; x.f = v; dc_puts(n); dc_hex(x.u); }
extern "C" { typedef void (*ctor_t)(void); extern ctor_t __ctors_ini[], __ctors_fin[]; }
#ifndef DCRUN_FPSCR
#define DCRUN_FPSCR 0x00040000  // al par y subnormales a cero, como KallistiOS (donde sh4zam corre sus pruebas)
#endif
void dcrun_begin(const char *suite, unsigned cases)
{
	uint32_t fp = DCRUN_FPSCR; asm volatile("lds %0, fpscr" : : "r"(fp));
	for (ctor_t *c = __ctors_ini; c < __ctors_fin; c++) if (*c && *c != (ctor_t)-1) (*c)();
	tmu_on(); dc_puts("SUITE "); dc_puts(suite); dc_puts(" "); dcrun_dec(cases); dc_puts("\n"); }
bool dcrun_case_begin(const char *name)
{
	unsigned k = n_case++;
	if (k < DCRUN_FIRST || k > DCRUN_LAST) return false;
#ifdef DCRUN_SALTA              // los casos demasiado largos para el simulador, separados por espacios (build.sh)
	for (const char *p = DCRUN_SALTA; *p; )
	{
		const char *a = name; while (*a && *a == *p) a++, p++;
		if (!*a && (!*p || *p == ' ')) { dc_puts("NOTA fuera por largo: "); dc_puts(name); dc_puts("\n"); return false; }
		while (*p && *p != ' ') p++;
		while (*p == ' ') p++;
	}
#endif
	dcrun_seed = 123456789u + k;    // cada caso con su semilla: no depende de los que corrieron antes
	c_name = name; c_checks = dcrun_checks; c_t0 = tmu(); return true;
}
void dcrun_case_end(int r)
{
	uint32_t dt = tmu() - c_t0;
	dc_puts(r == 0 ? "ok   " : r == 2 ? "SKIP " : "FAIL "); dc_puts(c_name);
	dc_puts(" c="); dcrun_dec(dcrun_checks - c_checks); dc_puts(" t="); dcrun_dec(dt); dc_puts("\n");
	if (r == 0) n_ok++; else if (r == 2) n_skip++; else n_bad++;
}
void dcrun_fail(const char *f, int l, const char *e) { dc_puts("  falla "); where(f, l); dc_puts(" "); dc_puts(e); dc_puts("\n"); }
void dcrun_from(const char *f, int l) { dc_puts("  desde "); where(f, l); dc_puts("\n"); }
void dcrun_skip(const char *w) { dc_puts("  salta: "); dc_puts(w); dc_puts("\n"); }
void dcrun_vals(float a, float p, float r, float ab, float e) { hexf("  dio ", a); hexf(" espera ", p); hexf(" rel ", r); hexf(" abs ", ab); hexf(" max ", e); dc_puts("\n"); }
int dcrun_end(void)
{
	dc_puts("TOTAL ok="); dcrun_dec(n_ok); dc_puts(" fail="); dcrun_dec(n_bad); dc_puts(" skip="); dcrun_dec(n_skip); dc_puts(" checks="); dcrun_dec(dcrun_checks); dc_puts("\n");
	return n_bad != 0;
}
extern "C" {
extern char __bss_end;
void *_sbrk(ptrdiff_t n) { static char *p; if (!p) p = &__bss_end; char *o = p; p += n; return o; }
int _write(int, const char *b, int n) { for (int i = 0; i < n; i++) dc_putc(b[i]); return n; }
int _read(int, char *, int) { return 0; }
int _close(int) { return -1; }
int _lseek(int, int, int) { return 0; }
int _isatty(int) { return 1; }
int _fstat(int, struct stat *s) { s->st_mode = S_IFCHR; return 0; }
int _kill(int, int) { errno = EINVAL; return -1; }
int _getpid(void) { return 1; }
void _exit(int c) { dc_puts("_exit\n"); dc_exit(c ? c : 1); for (;;) ; }
int _gettimeofday(struct timeval *t, void *) { uint32_t v = tmu(); t->tv_sec = v / 12500000u; t->tv_usec = (v % 12500000u) * 2 / 25; return 0; }
int gettimeofday(struct timeval *t, void *z) { return _gettimeofday(t, z); }
void __assert_func(const char *f, int l, const char *, const char *e) { dcrun_fail(f, l, e); dc_puts("ASSERT\n"); dc_exit(1); for (;;) ; }
}

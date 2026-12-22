// cpu_fpu_double.c: FPU en doble precisión (FPSCR.PR = 1). El SH-4 del Dreamcast la tiene y la usan KallistiOS
// (pvr_begin_queued_render pasa un entero a double al armar el fondo) y algunos juegos; el SH-4 de este core aún no:
// hoy da "slot illegal instruction". Por eso la prueba está marcada como falla conocida (cpu_fpu_double.xfail).
#include "dc_test.h"
static volatile double da = 1.5, db = -2.25, dc9 = 9.0;
static volatile unsigned int big = 3000000000u;
static u32 hi(double d) { union { double d; unsigned long long u; } x; x.d = d; return (u32)(x.u >> 32); }
static u32 lo(double d) { union { double d; unsigned long long u; } x; x.d = d; return (u32)x.u; }
int main(void)
{
	CHECK("dadd", hi(da + db), hi(-0.75));
	CHECK("dmul", hi(da * db), hi(-3.375));
	CHECK("ddiv", hi(dc9 / da), hi(6.0));
	CHECK("dsqrt", hi(__builtin_sqrt(dc9)), hi(3.0));
	CHECK("u2d", hi((double)big), hi(3000000000.0));
	CHECK("u2d_lo", lo((double)big), lo(3000000000.0));
	CHECK("d2f", (u32)(int)(float)(da * 10.0), 15);
	return 0;
}

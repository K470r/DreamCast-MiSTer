// cpu_fpu.c: FPU de precisión simple (lo que usan los juegos): suma, producto, división, raíz, conversión
#include "dc_test.h"
static volatile float fa = 1.5f, fb = -2.25f, fc = 9.0f;
static u32 bits(float f) { union { float f; u32 u; } x; x.f = f; return x.u; }
int main(void)
{
	CHECK("fadd", bits(fa + fb), bits(-0.75f));
	CHECK("fmul", bits(fa * fb), bits(-3.375f));
	CHECK("fdiv", bits(fc / fa), bits(6.0f));
	CHECK("fsqrt", bits(__builtin_sqrtf(fc)), bits(3.0f));
	CHECK("ftrc", (u32)(int)(fb * 10.0f), (u32)-22);
	CHECK("float", bits((float)(int)fc), bits(9.0f));
	float acc = 0; for (int i = 1; i <= 10; i++) acc += 1.0f / i;
	// FPSCR.RM = 1 (hacia cero, como lo deja la BIOS): el valor esperado se calculó con ese redondeo
	CHECK("harm10", bits(acc), 0x403B7434);
	return 0;
}

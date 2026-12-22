// cpu_alu.c: aritmética entera, desplazamientos, multiplicación, división paso a paso, banderas T, saltos retardados
#include "dc_test.h"
static volatile u32 vA = 0x12345678, vB = 0x9ABCDEF0, vC = 7, vZ = 0;
int main(void)
{
	u32 a = vA, b = vB;
	CHECK("add", a + b, 0xACF13568);
	CHECK("sub", b - a, 0x88888878);
	CHECK("and", a & b, 0x12345670);
	CHECK("xor", a ^ b, 0x88888888);
	CHECK("shl", a << 7, 0x1A2B3C00);
	CHECK("shr", b >> 9, 0x004D5E6F);
	CHECK("sar", (u32)((int)b >> 9), 0xFFCD5E6F);
	CHECK("mul", a * vC, 0x7F6E5D48);
	CHECK("mul64hi", (u32)(((unsigned long long)a * b) >> 32), 0x0B00EA4E);
	CHECK("div", b / vC, 0x161AFB46);
	CHECK("mod", b % vC, 6);
	CHECK("sdiv", (u32)((int)b / (int)vC), 0xF188B223);
	u32 s = 0; for (u32 i = 0; i < 100; i++) s += i * i;
	CHECK("loop", s, 328350);
	CHECK("zero", vZ, 0);
	return 0;
}

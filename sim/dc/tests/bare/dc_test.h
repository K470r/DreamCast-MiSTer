// dc_test.h: lo mínimo para pruebas de hardware sin sistema operativo: salida por SCIF (la ve el simulador como
// "SCIF: ..."), números en hex y el informe final "DCTEST PASS/FAIL" que run_tests.sh busca.
#pragma once
typedef unsigned int u32; typedef unsigned short u16; typedef unsigned char u8;
#define REG32(a) (*(volatile u32 *)(a))
#define REG16(a) (*(volatile u16 *)(a))
#define REG8(a)  (*(volatile u8 *)(a))
static inline void dc_putc(char c) { REG8(0xFFE8000C) = c; }
static inline void dc_puts(const char *s) { while (*s) dc_putc(*s++); }
static inline void dc_hex(u32 v) { for (int i = 28; i >= 0; i -= 4) dc_putc("0123456789ABCDEF"[(v >> i) & 15]); }
static int dc_fails;
#define CHECK(name, got, want) do { u32 g_ = (u32)(got), w_ = (u32)(want); dc_puts(g_ == w_ ? "ok   " : "FAIL "); dc_puts(name); \
	if (g_ != w_) { dc_puts(" got "); dc_hex(g_); dc_puts(" want "); dc_hex(w_); dc_fails++; } dc_putc('\n'); } while (0)
void dc_exit(int code)
{
	dc_puts(code == 0 && dc_fails == 0 ? "DCTEST PASS\n" : "DCTEST FAIL\n");
	for (;;) ;
}

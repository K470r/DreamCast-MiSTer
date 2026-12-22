// dc_test.h: lo mínimo para pruebas de hardware sin sistema operativo: salida por SCIF (la ve el simulador como
// "SCIF: ..."), números en hex y el informe final "DCTEST PASS/FAIL" que run_tests.sh busca.
#pragma once
typedef unsigned int u32; typedef unsigned short u16; typedef unsigned char u8;
#define REG32(a) (*(volatile u32 *)(a))
#define REG16(a) (*(volatile u16 *)(a))
#define REG8(a)  (*(volatile u8 *)(a))
// SCIF como lo usan KOS y el chip: transmisor encendido, esperar TDFE antes de escribir y borrarlo después
// (el core lee "vacío" siempre; Flycast y el hardware real sí esperan)
static int dc_scif_on;
static inline void dc_putc(char c)
{
	if (!dc_scif_on)
	{
		REG16(0xFFE80008) = 0;           // SCSCR2: apagado mientras se configura
		REG16(0xFFE80018) = 0x0006;      // SCFCR2: vaciar las FIFO
		REG16(0xFFE80000) = 0;           // SCSMR2: 8N1, reloj Pphi
		REG8(0xFFE80004) = 6;            // SCBRR2: ~115200 bps a 50 MHz
		REG16(0xFFE80018) = 0;
		REG16(0xFFE80008) = 0x0030;      // SCSCR2: TE | RE
		dc_scif_on = 1;
	}
	for (int t = 0; t < 100000 && !(REG16(0xFFE80010) & 0x20); t++) ;   // SCFSR2.TDFE
	REG8(0xFFE8000C) = c;
	REG16(0xFFE80010) = REG16(0xFFE80010) & ~0x60;                      // borrar TDFE y TEND
}
static inline void dc_puts(const char *s) { while (*s) dc_putc(*s++); }
static inline void dc_hex(u32 v) { for (int i = 28; i >= 0; i -= 4) dc_putc("0123456789ABCDEF"[(v >> i) & 15]); }
static int dc_fails;
#define CHECK(name, got, want) do { u32 g_ = (u32)(got), w_ = (u32)(want); dc_puts(g_ == w_ ? "ok   " : "FAIL "); dc_puts(name); \
	if (g_ != w_) { dc_puts(" got "); dc_hex(g_); dc_puts(" want "); dc_hex(w_); dc_fails++; } dc_putc('\n'); } while (0)
// modo de video 640x480 NTSC entrelazado, frame buffer RGB565 en 0x05000000, como vid_set_mode de KOS
static inline void dc_video_640x480_565(void)
{
	volatile u32 *pvr = (volatile u32 *)0xA05F8000;
	pvr[0x44 / 4] = 1 << 2;                                    // FB_R_CTRL: RGB565 (apagado mientras se programa)
	pvr[0x48 / 4] = 1;                                         // FB_W_CTRL: RGB565
	pvr[0x4C / 4] = 640 * 2 / 8;                               // FB_W_LINESTRIDE
	pvr[0x5C / 4] = (640 * 2 / 4 - 1) | ((240 - 1) << 10) | ((640 * 2 / 4 + 1) << 20);   // FB_R_SIZE
	pvr[0x50 / 4] = 0; pvr[0x54 / 4] = 640 * 2;                // FB_R_SOF1/2: campos par e impar
	pvr[0xCC / 4] = (21 << 16) | 260;                          // SPG_VBLANK_INT
	pvr[0xD0 / 4] = 0x150;                                     // SPG_CONTROL: NTSC entrelazado
	pvr[0xD4 / 4] = (126 << 16) | 837;                         // SPG_HBLANK
	pvr[0xDC / 4] = (36 << 16) | 516;                          // SPG_VBLANK
	pvr[0xD8 / 4] = (524 << 16) | 857;                         // SPG_LOAD: líneas y relojes
	pvr[0xEC / 4] = 164;                                       // VO_STARTX
	pvr[0xF0 / 4] = (18 << 16) | 18;                           // VO_STARTY
	pvr[0x40 / 4] = 0;                                         // VO_BORDER_COL
	pvr[0xE8 / 4] = 0x00160000;                                // VO_CONTROL: sin blanking (tras el reset vale 0x108)
	pvr[0x44 / 4] = 1 | (1 << 2);                              // FB_R_CTRL: encendido
}
void dc_exit(int code)
{
	dc_puts(code == 0 && dc_fails == 0 ? "DCTEST PASS\n" : "DCTEST FAIL\n");
	for (;;) ;
}

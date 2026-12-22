// video_fb.c: la ruta de video sin el TA: la CPU llena un frame buffer RGB565 de 640x480 entrelazado en la memoria de
// video (como hace la BIOS con sus pantallas) y lo muestra con FB_R_*/SPG_CONTROL. El simulador captura la salida del
// conector; check_video.py compara el cuadro con el patrón esperado (barras de color + degradado + cuadrícula).
#include "dc_test.h"
#define PVR(o) REG32(0xA05F8000 + (o))
static u16 rgb565(u32 r, u32 g, u32 b) { return (u16)(((r >> 3) << 11) | ((g >> 2) << 5) | (b >> 3)); }
static const u32 bars[8] = {0xFFFFFF, 0xFFFF00, 0x00FFFF, 0x00FF00, 0xFF00FF, 0xFF0000, 0x0000FF, 0x000000};
u16 pattern(int x, int y)
{
	if ((x & 63) == 0 || (y & 63) == 0) return rgb565(128, 128, 128);          // cuadrícula
	if (y < 320) { const u32 c = bars[x >> 7 & 7]; return rgb565(c >> 16, (c >> 8) & 255, c & 255); }
	const u32 v = ((u32)x * 26165) >> 16;                                         // degradados
	return y < 400 ? rgb565(v, v, v) : rgb565(v, 255 - v, (y - 400) * 3);
}
int main(void)
{
	REG32(0xFF000038) = (0x05000000 >> 26) << 2;     // QACR0/1: área 1 (memoria de video)
	REG32(0xFF00003C) = (0x05000000 >> 26) << 2;
	// de a dos pixeles por escritura de 32 bits, y cada fila calculada una sola vez
		static u32 row[320];
	for (int y = 0; y < 480; y++)
	{
		if (y == 0 || y == 1 || (y & 63) < 2 || y >= 320)
			for (int x = 0; x < 640; x += 2) row[x / 2] = pattern(x, y) | (u32)pattern(x + 1, y) << 16;
		// por las store queues (32 bytes por ráfaga), como los juegos: también prueba QACR, SQ y PREF
		for (int i = 0; i < 320; i += 8)
		{
			const u32 dst = 0x05000000 + (u32)(y * 320 + i) * 4;
			volatile u32 *sq = (volatile u32 *)(0xE0000000 | (dst & 0x03FFFFE0));
			for (int k = 0; k < 8; k++) sq[k] = row[i + k];
			__asm__ volatile ("pref @%0" : : "r"(sq) : "memory");
		}
	}
	PVR(0x50) = 0;                                    // FB_R_SOF1: líneas pares
	PVR(0x54) = 640 * 2;                              // FB_R_SOF2: impares
	PVR(0x5C) = (640 * 2 / 4 - 1) | ((240 - 1) << 10) | ((640 * 2 / 4 + 1) << 20);   // FB_R_SIZE
	PVR(0xD0) = 0x150;                                // SPG_CONTROL: NTSC entrelazado
	PVR(0x44) = 1 | (1 << 2);                         // FB_R_CTRL: activo, RGB565
	PVR(0xE8) = 0x00160000;                           // VO_CONTROL: quita el blanking del video (tras el reset vale 1)
	dc_puts("frame buffer listo\n");
	return 0;
}

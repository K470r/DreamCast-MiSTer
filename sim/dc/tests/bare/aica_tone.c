// aica_tone.c: el AICA sin el ARM: la CPU deja un período de seno PCM16 (64 muestras) en la RAM de sonido y programa
// el canal 0 para tocarlo en bucle a 44,1 kHz con OCT=0 y FNS=0, o sea 44100/64 = 689 Hz, al centro y volumen máximo.
// aica_tone.check.py busca ese tono en audio.wav (frecuencia y nivel en los dos canales).
#include "dc_test.h"
#define AICA(o) REG32(0xA0700000 + (o))
static void g2_wait(void) { while (REG32(0xA05F688C) & 0x11) ; }     // FIFO del G2 vacía antes de escribir
static const short sine64[64] = {
	0, 3211, 6392, 9511, 12539, 15446, 18204, 20787, 23169, 25329, 27244, 28897, 30272, 31356, 32137, 32609,
	32767, 32609, 32137, 31356, 30272, 28897, 27244, 25329, 23169, 20787, 18204, 15446, 12539, 9511, 6392, 3211,
	0, -3211, -6392, -9511, -12539, -15446, -18204, -20787, -23169, -25329, -27244, -28897, -30272, -31356, -32137, -32609,
	-32767, -32609, -32137, -31356, -30272, -28897, -27244, -25329, -23169, -20787, -18204, -15446, -12539, -9511, -6392, -3211};
int main(void)
{
	const u32 SA = 0x10000;                              // la muestra en la RAM de sonido
	for (int i = 0; i < 64; i += 2)
	{
		if ((i & 15) == 0) g2_wait();
		REG32(0xA0800000 + SA + i * 2) = (u16)sine64[i] | (u32)(u16)sine64[i + 1] << 16;
	}
	g2_wait();
	AICA(0x2800) = 0x000F;                               // MVOL máximo
	AICA(0x04) = SA & 0xFFFF;                            // SA (bajo)
	AICA(0x08) = 0;                                      // LSA
	AICA(0x0C) = 64;                                     // LEA
	AICA(0x10) = 0x1F;                                   // AR = 31, D1R = D2R = 0
	AICA(0x14) = 0x0000;                                 // RR, DL = 0
	AICA(0x18) = 0;                                      // OCT = 0, FNS = 0
	g2_wait();
	AICA(0x24) = 0x0F00;                                 // DISDL = 15, DIPAN = 0 (centro)
	AICA(0x28) = 0x0024;                                 // TL = 0 (sin atenuación), LPOFF: sin el filtro (con FLV en 0 cortaría todo)
	AICA(0x00) = (SA >> 16) | (1 << 9) | (1 << 14);      // LPCTL (bucle), PCM16, KYONB
	AICA(0x00) = (SA >> 16) | (1 << 9) | (1 << 14) | (1 << 15);   // KYONEX: arranca
	dc_puts("tono en marcha\n");
	return 0;
}

// dcmap.h: dónde vive cada memoria de la máquina dentro de la DDR3 (rtl/aw_pkg.sv) y los nombres de las zonas de
// registros del Dreamcast, para el simulador dcsim.cpp.
//
// Hoy el árbol corre en modo de compatibilidad (la rama no NAOMI de aw_sys.sv, con aw_cart/aw_io de Atomiswave en
// sim/dc/compat/): sus memorias ya tienen los tamaños del Dreamcast (16 MB principal, 8 MB de video, 2 MB de sonido).
// Cuando la fase 1 defina el mapa propio del Dreamcast en aw_pkg.sv (macro DREAMCAST), se compila con
// -DDC_MAP_DREAMCAST y estos valores deben copiarse de allí.
#pragma once
#include <cstdint>
#include <cstdio>

namespace dcmap {
#ifdef DC_MAP_DREAMCAST
// TODO fase 1: copiar de rtl/aw_pkg.sv (rama DREAMCAST) cuando exista
static const uint64_t HDR_AT  = 0x24000000, BIOS_AT = 0x24020000, BIOS_LEN = 0x200000;
static const uint64_t FLASH_AT = 0x24220000, FLASH_LEN = 0x20000;
static const uint64_t MAIN_AT = 0x38100000, MAIN_LEN = 0x1000000;
static const uint64_t VRAM_AT = 0x39100000, VRAM_LEN = 0x800000;
static const uint64_t SND_AT  = 0x39900000, SND_LEN  = 0x200000;
#else
// compatibilidad (aw_pkg.sv sin NAOMI)
static const uint64_t HDR_AT  = 0x24000000, BIOS_AT = 0x24020000, BIOS_LEN = 0x20000;
static const uint64_t FLASH_AT = 0x39B00000, FLASH_LEN = 0x20000;   // (la SRAM de respaldo hace de flash)
static const uint64_t MAIN_AT = 0x38100000, MAIN_LEN = 0x1000000;
static const uint64_t VRAM_AT = 0x39100000, VRAM_LEN = 0x800000;
static const uint64_t SND_AT  = 0x39900000, SND_LEN  = 0x200000;
#endif
static const uint64_t FB_AT = 0x3A000000;   // el frame buffer del renderizador (aw2d_fbw), 4096 bytes por fila

// zona de un registro (dirección física de 29 bits) para las trazas
static inline const char* region(uint32_t a)
{
	a &= 0x1FFFFFFF;
	if (a >= 0x005F6800 && a < 0x005F6900) return "SB";        // Holly: bloque de sistema (DMA, interrupciones)
	if (a >= 0x005F6C00 && a < 0x005F6D00) return "MAPLE";
	if (a >= 0x005F7000 && a < 0x005F7400) return "GDROM";     // G1: unidad GD-ROM (ATA)
	if (a >= 0x005F7400 && a < 0x005F7800) return "G1";
	if (a >= 0x005F7800 && a < 0x005F7C00) return "G2";
	if (a >= 0x005F7C00 && a < 0x005F8000) return "PVRIF";     // PVR: DMA y control de interfaz
	if (a >= 0x005F8000 && a < 0x005FA000) return "PVR";       // PowerVR2 núcleo (TA, ISP/TSP, SPG)
	if (a >= 0x00600000 && a < 0x00700000) return "MODEM";
	if (a >= 0x00700000 && a < 0x00708000) return "AICA";
	if (a >= 0x00710000 && a < 0x00710010) return "RTC";
	if (a >= 0x00800000 && a < 0x01000000) return "SNDRAM";
	if (a >= 0x01000000 && a < 0x02000000) return "EXT";
	if (a >= 0x10000000 && a < 0x14000000) return "TA";
	if (a >= 0x1F000000) return "SH4";                          // registros internos del SH-4 (P4)
	return "?";
}
}

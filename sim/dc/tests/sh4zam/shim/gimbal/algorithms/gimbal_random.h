#pragma once
#include <stdint.h>
#include <stddef.h>
// el generador por defecto de libgimbal (Lehmer, 48271, módulo 2^31 - 1, semilla 123456789), en enteros
extern uint32_t dcrun_seed;
static inline int gblRand(void)
{
	uint64_t p = (uint64_t)dcrun_seed * 48271u;
	uint32_t r = (uint32_t)(p & 0x7fffffffu) + (uint32_t)(p >> 31);
	if (r >= 0x7fffffffu) r -= 0x7fffffffu;
	return (int)(dcrun_seed = r);
}
static inline float gblRand01_(void) { return (float)gblRand() / 2147483647.0f; }
static inline float gblRandUniform(float a, float b) { return a + (b - a) * gblRand01_(); }
static inline float gblRandf(void) { return gblRandUniform(1.17549435e-38f, 3.40282347e+38f); }
static inline int gblRandEquilikely(int a, int b) { return a + (int)((b - a + 1) * gblRand01_()); }
static inline void gblRandBuffer(void *p, size_t n) { for (size_t i = 0; i < n; ++i) ((uint8_t *)p)[i] = (uint8_t)gblRandEquilikely(0, 255); }
static inline void gblSeedRand(uint8_t, uint64_t) {}      // en libgimbal tampoco cambia este generador

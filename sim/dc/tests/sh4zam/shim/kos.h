// kos.h: lo que shz_test.hpp toma de KallistiOS, sin KallistiOS. Las pruebas corren con las interrupciones cerradas; los
// contadores PMCR no están en el core (se escriben y no pasa nada), así que las comparaciones de velocidad no se usan.
#pragma once
#include <stdint.h>
#include <stddef.h>
#define KOS_VERSION_BELOW(a, b, c) 0
#define PRFC0 0
#define PRFC1 1
#define PMCR_COUNT_CPU_CYCLES 0
#define PMCR_ELAPSED_TIME_MODE 0x23
#define PMCR_PARALLEL_INSTRUCTION_ISSUED_MODE 0x14
#define PMCR_PIPELINE_FREEZE_BY_DCACHE_MISS_MODE 0x22
typedef int irq_mask_t;
static inline irq_mask_t irq_disable(void) { return 0; }
static inline void irq_restore(irq_mask_t) {}
// las rutinas de matrices de KallistiOS solo salen en las comparaciones de velocidad, como la otra mitad: aquí no hacen nada
typedef __attribute__((aligned(8))) float matrix_t[4][4];
static inline void mat_load(const matrix_t *) {}
static inline void mat_store(matrix_t *) {}
static inline void mat_apply(const matrix_t *) {}
static inline void mat_scale(float, float, float) {}
static inline void mat_translate(float, float, float) {}
static inline void mat_identity(void) {}
// caché de datos y colas de guardado, lo que pide la suite de memoria (con las direcciones del manual del SH-4)
static inline void dcache_inval_range(uintptr_t p, size_t n) { for (uintptr_t a = p & ~31u; a < p + n; a += 32) asm volatile("ocbi @%0" : : "r"(a) : "memory"); }
static inline uint32_t *sq_lock(void *d)
{
	uintptr_t a = (uintptr_t)d; uint32_t q = (a >> 24) & 0x1C;
	*(volatile uint32_t *)0xFF000038 = q; *(volatile uint32_t *)0xFF00003C = q;      // QACR0 y QACR1
	return (uint32_t *)(0xE0000000 | (a & 0x03FFFFE0));
}
static inline void sq_unlock(void) { volatile uint32_t *s = (volatile uint32_t *)0xE0000000; s[0] = 0; s[8] = 0; }   // espera a las dos colas
static inline void *sq_fast_cpy(void *d, const void *s, size_t n)
{
	uint32_t *q = (uint32_t *)d; const uint32_t *p = (const uint32_t *)s;
	for (; n; n--, q += 8) { for (int i = 0; i < 8; i++) q[i] = *p++; asm volatile("pref @%0" : : "r"(q) : "memory"); }
	return d;
}

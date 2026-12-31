// la biblioteca fastmem de kos-ports no está: su caso (memcpy_fast) corre el memcpy de newlib y solo prueba el arnés
#pragma once
#include <string.h>
#define memcpy_fast memcpy_newlib_
static inline void *memcpy_newlib_(void *d, const void *s, size_t n) { return __builtin_memcpy(d, s, n); }

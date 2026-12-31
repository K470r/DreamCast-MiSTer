// <string.h> mínimo para compilar sin newlib (fpu_chip.c define memcpy)
#pragma once
void *memcpy(void *d, const void *s, __SIZE_TYPE__ n);

// dcrun.h: el corredor de los casos (dcrun.cpp): cuenta, imprime por el SCIF y termina con DCTEST PASS / FAIL
#pragma once
extern unsigned dcrun_checks;
void dcrun_begin(const char *suite, unsigned cases);
bool dcrun_case_begin(const char *name);
void dcrun_case_end(int result);
int  dcrun_end(void);
void dcrun_fail(const char *file, int line, const char *expr);
void dcrun_from(const char *file, int line);
void dcrun_skip(const char *why);
void dcrun_vals(float actual, float precise, float rel, float abs, float eps);
void dcrun_puts(const char *s);
void dcrun_dec(unsigned v);

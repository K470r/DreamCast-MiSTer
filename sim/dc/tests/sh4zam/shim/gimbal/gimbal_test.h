// gimbal_test.h: lo mínimo de libgimbal que usan las pruebas de sh4zam, para correrlas sin sistema operativo en el SH-4
// del core. Escrito para este repo (GPL-3 como el resto); los nombres son los de libgimbal porque las pruebas los usan.
// Igual que en libgimbal, una comprobación que falla termina su caso; aquí además se cuenta y se imprime por el SCIF.
#pragma once
#include <stdint.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <float.h>
#include "../dcrun.h"
#include <gimbal/algorithms/gimbal_random.h>

struct GblTestSuite { int unused; };
struct GblContext   { int unused; };
typedef int GBL_RESULT;
#define GBL_RESULT_SUCCESS 0
#define GBL_RESULT_ERROR   1
#define GBL_RESULT_SKIPPED 2
#define GBL_DECLS_BEGIN
#define GBL_DECLS_END
#define GBL_DERIVE_EMPTY_TYPE(name, base) typedef struct name { int unused; } name;
#define GBL_NO_INLINE __attribute__((noinline))
#define GBL_SELF_TYPE_NAME pSelf
#define GBL_COUNT_OF(a) (sizeof(a) / sizeof((a)[0]))
#define GBL_UNUSED(...) ((void)0)

#define GBL_CTX_BEGIN(ctx) GBL_RESULT gblResult_ = GBL_RESULT_SUCCESS; (void)gblResult_
#define GBL_CTX_END()      return gblResult_

#define GBL_TEST_GLUE__(a, b) a##_##b##_
#define GBL_TEST_GLUE_(a, b)  GBL_TEST_GLUE__(a, b)
#define GBL_TEST_STR__(x) #x
#define GBL_TEST_STR_(x)  GBL_TEST_STR__(x)

#define GBL_TEST_VERIFY(...) do { dcrun_checks++; if (!(__VA_ARGS__)) { dcrun_fail(__FILE__, __LINE__, #__VA_ARGS__); return GBL_RESULT_ERROR; } } while (0)
#define GBL_TEST_CALL(...)   do { gblResult_ = (__VA_ARGS__); if (gblResult_ != GBL_RESULT_SUCCESS) { if (gblResult_ == GBL_RESULT_ERROR) dcrun_from(__FILE__, __LINE__); return gblResult_; } } while (0)
#define GBL_TEST_SKIP(why)   do { dcrun_skip(why); return GBL_RESULT_SKIPPED; } while (0)
#define GBL_TEST_FAIL(...)   do { dcrun_fail(__FILE__, __LINE__, "GBL_TEST_FAIL"); return GBL_RESULT_ERROR; } while (0)
#define GBL_TEST_COMPARE(a, b) GBL_TEST_VERIFY((a) == (b))

enum { GBL_TEST_ERROR_ABSOLUTE, GBL_TEST_ERROR_RELATIVE, GBL_TEST_ERROR_FUZZY };
// las mismas cuentas de gimbal_numeric.c (con el valor exacto casi cero, el relativo es 0 o infinito)
#define GBL_TEST_ERRORF(actual, precise, epsilon, cmp) do { \
	const float gbA_ = (actual), gbP_ = (precise), gbE_ = (epsilon); \
	const float gbAb_ = fabsf(gbA_ - gbP_), gbRe_ = (fabsf(gbP_) > FLT_EPSILON) ? gbAb_ / fabsf(gbP_) : gbAb_ < 0.0001f ? 0.0f : INFINITY; \
	dcrun_checks++; \
	if (((cmp) == GBL_TEST_ERROR_ABSOLUTE && gbAb_ > gbE_) || ((cmp) == GBL_TEST_ERROR_RELATIVE && gbRe_ > gbE_) || (gbAb_ > gbE_ && gbRe_ > gbE_)) { \
		dcrun_fail(__FILE__, __LINE__, #actual); dcrun_vals(gbA_, gbP_, gbRe_, gbAb_, gbE_); return GBL_RESULT_ERROR; } } while (0)

static inline bool gblFloatEquals(float a, float b, float e = FLT_EPSILON) { return fabsf(a - b) <= e; }

#define GBL_TEST_FIXTURE_NONE
#define GBL_TEST_INIT_NONE
#define GBL_TEST_FINAL_NONE
#define GBL_TEST_CASE(name) static GBL_RESULT GBL_TEST_GLUE_(GBL_SELF_TYPE, name)(GblTestSuite *pSelf, GblContext *pCtx) { \
	(void)pSelf; (void)pCtx; GBL_CTX_BEGIN(pCtx);
#define GBL_TEST_CASE_END GBL_CTX_END(); }

struct dcrun_case { const char *name; GBL_RESULT (*fn)(GblTestSuite *, GblContext *); };
#define GBL_PARENS_ ()
#define GBL_EXPAND_(...)  GBL_EXPAND4_(GBL_EXPAND4_(GBL_EXPAND4_(GBL_EXPAND4_(__VA_ARGS__))))
#define GBL_EXPAND4_(...) GBL_EXPAND3_(GBL_EXPAND3_(GBL_EXPAND3_(GBL_EXPAND3_(__VA_ARGS__))))
#define GBL_EXPAND3_(...) GBL_EXPAND2_(GBL_EXPAND2_(GBL_EXPAND2_(GBL_EXPAND2_(__VA_ARGS__))))
#define GBL_EXPAND2_(...) GBL_EXPAND1_(GBL_EXPAND1_(GBL_EXPAND1_(GBL_EXPAND1_(__VA_ARGS__))))
#define GBL_EXPAND1_(...) __VA_ARGS__
#define GBL_EACH_(...)    __VA_OPT__(GBL_EXPAND_(GBL_EACH1_(__VA_ARGS__)))
#define GBL_EACH1_(n, ...) { #n, GBL_TEST_GLUE_(GBL_SELF_TYPE, n) }, __VA_OPT__(GBL_EACH2_ GBL_PARENS_ (__VA_ARGS__))
#define GBL_EACH2_() GBL_EACH1_
#define GBL_TEST_REGISTER(...) \
	int main(void) { \
		static const dcrun_case cases[] = { GBL_EACH_(__VA_ARGS__) }; \
		GblTestSuite s = {}; GblContext c = {}; \
		dcrun_begin(GBL_TEST_STR_(GBL_SELF_TYPE), sizeof(cases) / sizeof(cases[0])); \
		for (const dcrun_case &k : cases) if (dcrun_case_begin(k.name)) dcrun_case_end(k.fn(&s, &c)); \
		return dcrun_end(); \
	}

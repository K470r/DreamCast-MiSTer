// shz_pre.h: antes que nada en cada suite. La libstdc++ de una cadena sin sistema operativo puede venir sin las
// funciones de C99 en std:: (_GLIBCXX_USE_C99_MATH_FUNCS); newlib las tiene en el espacio global.
#pragma once
#include <cmath>
#ifndef _GLIBCXX_USE_C99_MATH_FUNCS
#include <math.h>
namespace std {
#define F1(n) using ::n; using ::n##f; inline float n(float x) { return ::n##f(x); }
	F1(erf) F1(log1p) F1(expm1) F1(log2) F1(exp2) F1(cbrt) F1(round) F1(trunc) F1(rint) F1(nearbyint) F1(asinh) F1(acosh) F1(atanh) F1(tgamma) F1(lgamma)
#undef F1
#define F2(n) using ::n; using ::n##f; inline float n(float x, float y) { return ::n##f(x, y); }
	F2(fmax) F2(fmin) F2(hypot) F2(copysign) F2(remainder) F2(fdim)
#undef F2
	using ::fma; using ::fmaf; using ::lround; using ::lroundf;
}
#endif

// fpu_clk.c: cuántos relojes de la CPU cuesta cada instrucción de la FPU, medido por el propio programa con el TMU1.
// Cada tramo son 16 copias de la instrucción (o del grupo), VUELTAS vueltas, dentro de la caché de instrucciones; la escala
// de TMU a relojes sale de dos tramos de NOP (1 reloj cada uno en este core). Dos números por instrucción:
//   seguidas: cada una con registros que ninguna otra usa (lo que tarda en poder empezar la siguiente)
//   en cadena: cada una lee el resultado de la anterior (lo que tarda en dar el resultado)
// No tiene valores que pasar o fallar: comprueba solo que el core no se cuelga y escribe la tabla (x10 relojes).
#include "dc_test.h"
#define TCNT REG32(0xFFD80018)
static float mem[64] __attribute__((aligned(32)));
#define R16(x) x x x x x x x x x x x x x x x x
#define R4(x) x x x x
#define R8(x) x x x x x x x x
#define VUELTAS 256
static u32 nop16, nop48;   // cuentas del TMU para VUELTAS x 16 y x 48 NOP: la diferencia son 32 relojes por vuelta, sin el fin del bucle
#define RUN(body) ({ u32 a_, b_; int n_ = VUELTAS; float *p_ = mem; u32 q_ = 0xE0000000; \
	asm volatile("fschg\n\tfschg\n\t" \
		"fldi1 fr0\n\tfldi1 fr1\n\tfldi1 fr2\n\tfldi1 fr3\n\tfldi1 fr4\n\tfldi1 fr5\n\tfldi1 fr6\n\tfldi1 fr7\n\t" \
		"fldi1 fr8\n\tfldi1 fr9\n\tfldi1 fr10\n\tfldi1 fr11\n\tfldi1 fr12\n\tfldi1 fr13\n\tfldi1 fr14\n\tfldi1 fr15\n\t" \
		"flds fr0, fpul\n\t" \
		".balign 32\n9:\n\t" body "\n\tdt %2\n\tbf 9b\n\t" : "=&r"(a_), "=&r"(b_), "+r"(n_), "+r"(p_), "+r"(q_) : : \
		"fr0","fr1","fr2","fr3","fr4","fr5","fr6","fr7","fr8","fr9","fr10","fr11","fr12","fr13","fr14","fr15","fpul","t","r0","r1","r2","memory"); (void)a_; (void)b_; })
// cada tramo en su propia función (anidada, de GCC): juntos no caben en el alcance de los saltos del SH-4
#define T(name, per, body) do { __attribute__((noinline)) void f_(void) { u32 t_ = 0; \
	for (int k_ = 0; k_ < 2; k_++) { u32 s_ = TCNT; RUN(body); t_ = s_ - TCNT; } put(name, per, t_); } f_(); } while (0)
static void dec(u32 v) { char b[12]; int i = 11; b[i] = 0; do { b[--i] = '0' + v % 10; v /= 10; } while (v); dc_puts(b + i); }
// lo que cuesta cada una, en décimas de reloj, sin el fin de la vuelta (que los tramos de NOP también tienen)
static void put(const char *n, int per, u32 t)
{
	int d = nop48 - nop16;
	int c10 = (((int)t - (int)nop16) * 320 + d / 2) / d + 160;     // décimas de reloj por vuelta
	c10 = (c10 + per / 2) / per;
	dc_puts("clk "); dc_puts(n); dc_puts(" "); dec(c10); dc_puts("\n");
}
int main(void)
{
	REG8(0xFFD80004) &= ~2; REG32(0xFFD80014) = 0xFFFFFFFF; REG32(0xFFD80018) = 0xFFFFFFFF; REG16(0xFFD8001C) = 0; REG8(0xFFD80004) |= 2;
	__attribute__((noinline)) void cal(void) { for (int k = 0; k < 2; k++) { u32 s = TCNT; RUN(R16("nop\n\t")); nop16 = s - TCNT; } }
	cal();
	__attribute__((noinline)) void cal2(void) { for (int k = 0; k < 2; k++) { u32 s = TCNT; RUN(R16("nop\n\tnop\n\tnop\n\t")); nop48 = s - TCNT; } }
	cal2();
	dc_puts("tmu nop16 "); dec(nop16); dc_puts(" nop48 "); dec(nop48); dc_puts("\n");
	T("nop", 16, R16("nop\n\t"));
	T("fadd_seguidas", 16, R8("fadd fr1, fr2\n\tfadd fr3, fr4\n\t"));
	T("fadd_cadena", 16, R16("fadd fr1, fr2\n\t"));
	T("fmul_seguidas", 16, R4("fmul fr1, fr2\n\tfmul fr1, fr3\n\tfmul fr1, fr4\n\tfmul fr1, fr5\n\t"));
	T("fmul_cadena", 16, R16("fmul fr1, fr2\n\t"));
	T("fmac_seguidas", 16, R4("fmac fr0, fr1, fr2\n\tfmac fr0, fr1, fr3\n\tfmac fr0, fr1, fr4\n\tfmac fr0, fr1, fr5\n\t"));
	T("fmac_cadena", 16, R16("fmac fr0, fr1, fr2\n\t"));
	T("fdiv_seguidas", 16, R4("fdiv fr1, fr2\n\tfdiv fr1, fr3\n\tfdiv fr1, fr4\n\tfdiv fr1, fr5\n\t"));
	T("fdiv_cadena", 16, R16("fdiv fr1, fr2\n\t"));
	T("fsqrt_seguidas", 16, R4("fsqrt fr2\n\tfsqrt fr3\n\tfsqrt fr4\n\tfsqrt fr5\n\t"));
	T("fsqrt_cadena", 16, R16("fsqrt fr2\n\t"));
	T("fsrra_seguidas", 16, R4("fsrra fr2\n\tfsrra fr3\n\tfsrra fr4\n\tfsrra fr5\n\t"));
	T("fsrra_cadena", 16, R16("fsrra fr2\n\t"));
	T("fipr_seguidas", 16, R4("fipr fv0, fv4\n\tfipr fv0, fv8\n\tfipr fv0, fv12\n\tfipr fv0, fv4\n\t"));
	T("fipr_cadena", 16, R16("fipr fv0, fv4\n\t"));
	T("ftrv_seguidas", 16, R4("ftrv xmtrx, fv0\n\tftrv xmtrx, fv4\n\tftrv xmtrx, fv8\n\tftrv xmtrx, fv12\n\t"));
	T("ftrv_cadena", 16, R16("ftrv xmtrx, fv0\n\t"));
	T("fsca_seguidas", 16, R4("fsca fpul, dr2\n\tfsca fpul, dr4\n\tfsca fpul, dr6\n\tfsca fpul, dr8\n\t"));
	T("fsca_y_uso", 8, R8("fsca fpul, dr2\n\tfadd fr2, fr3\n\t"));
	T("float_seguidas", 16, R4("float fpul, fr2\n\tfloat fpul, fr3\n\tfloat fpul, fr4\n\tfloat fpul, fr5\n\t"));
	T("float_y_uso", 8, R8("float fpul, fr2\n\tfmov fr2, fr3\n\t"));
	T("ftrc_seguidas", 16, R16("ftrc fr1, fpul\n\t"));
	T("ftrc_y_sts", 8, R8("ftrc fr1, fpul\n\tsts fpul, r0\n\t"));
	T("lds_y_float", 8, R8("lds r0, fpul\n\tfloat fpul, fr2\n\t"));
	T("fcmpgt_seguidas", 16, R16("fcmp/gt fr1, fr2\n\t"));
	T("fcmpgt_y_movt", 8, R8("fcmp/gt fr1, fr2\n\tmovt r0\n\t"));
	T("fmov_reg", 16, R16("fmov fr1, fr2\n\t"));
	T("fneg_cadena", 16, R16("fneg fr2\n\t"));
	T("fldi0", 16, R16("fldi0 fr2\n\t"));
	T("fmovs_carga", 16, R4("fmov.s @%3, fr2\n\tfmov.s @%3, fr3\n\tfmov.s @%3, fr4\n\tfmov.s @%3, fr5\n\t"));
	T("fmovs_carga_y_fadd", 8, R8("fmov.s @%3, fr2\n\tfadd fr2, fr3\n\t"));
	T("fmovs_guarda", 16, R16("fmov.s fr2, @%3\n\t"));
	T("fadd_y_guarda", 8, R8("fadd fr1, fr2\n\tfmov.s fr2, @%3\n\t"));
	T("fmovd_carga", 14, "fschg\n\t" R8("fmov.d @%3, dr2\n\t") R4("fmov.d @%3, dr4\n\t") "fmov.d @%3, dr4\n\tfmov.d @%3, dr2\n\tfschg\n\t");
	T("fmovd_guarda", 14, "fschg\n\t" R8("fmov.d dr2, @%3\n\t") R4("fmov.d dr4, @%3\n\t") "fmov.d dr4, @%3\n\tfmov.d dr2, @%3\n\tfschg\n\t");
	T("fmovd_reg", 14, "fschg\n\t" R8("fmov dr2, dr4\n\t") R4("fmov dr2, dr6\n\t") "fmov dr2, dr4\n\tfmov dr2, dr6\n\tfschg\n\t");
	T("fschg", 16, R16("fschg\n\t"));
	T("frchg", 16, R16("frchg\n\t"));
	T("lds_fpscr", 8, "sts fpscr, r0\n\t" R8("lds r0, fpscr\n\t"));
	T("add_ent", 16, R16("add #1, r0\n\t"));
	T("mull_y_sts", 8, R8("mul.l r0, r1\n\tsts macl, r2\n\t"));
	T("movl_carga_y_add", 8, R8("mov.l @%3, r0\n\tadd #1, r0\n\t"));
	T("pref_cacheado", 16, R16("pref @%3\n\t"));
	T("fsca_carga_media", 1, "fsca fpul, dr2\n\t");
	T("fipr_y_guarda", 8, R8("fipr fv0, fv4\n\tfmov.s fr7, @%3\n\t"));
	T("ftrv_y_guarda", 8, R8("ftrv xmtrx, fv0\n\tfmov.s fr0, @%3\n\t"));
	T("fdiv_con_fmul", 8, R8("fdiv fr1, fr2\n\tfmul fr1, fr3\n\tfmul fr1, fr4\n\tfmul fr1, fr5\n\t"));
	// un vértice como los de sh4zam y los juegos: cargar, transformar, dividir por w, guardar
	T("vertice", 1, "fmov.s @%3+, fr4\n\tfmov.s @%3+, fr5\n\tfmov.s @%3+, fr6\n\tfldi1 fr7\n\tftrv xmtrx, fv4\n\tfldi1 fr2\n\tfdiv fr7, fr2\n\t"
		"fmul fr2, fr4\n\tfmul fr2, fr5\n\tadd #32, %3\n\tfmov.s fr2, @-%3\n\tfmov.s fr5, @-%3\n\tfmov.s fr4, @-%3\n\tadd #-32, %3\n\t");
	return 0;
}

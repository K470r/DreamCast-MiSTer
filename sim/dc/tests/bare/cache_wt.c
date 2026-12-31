// cache_wt.c: el SH-4 con CCR = 0x92B (escritura directa en P0/U0/P3, RAM de la caché de operandos, invalidar las dos
// cachés), como lo escribe el arranque de un disco (Yukawa, 2026-12-24: el core se detenía justo después), y el bucle de
// borrado de ese arranque (bytes de un inicio a un fin leídos de memoria, el índice en la pila), con la pila en la RAM
// principal y en la RAM de la caché (0x7C000000).
#include "dc_test.h"

static volatile u32 lims[2];
static u8 area[256];

// el bucle tal como lo trae el disco (8C0083C0..8C0083F2): r4 apunta a {inicio, fin}
extern void clr(volatile u32 *l) asm("clr");       // sin el _ que sh-elf antepone
__asm__(
"	.align 2\n"
"	.global clr\n"
"clr:\n"
"	add	#-8,r15\n"
"	mov.l	@r4,r1\n"
"	mov.l	r1,@(4,r15)\n"
"	bra	2f\n"
"	nop\n"
"1:	mov.l	@(4,r15),r2\n"
"	mov	#0,r3\n"
"	mov.b	r3,@r2\n"
"	mov.l	@(4,r15),r2\n"
"	add	#1,r2\n"
"	mov.l	r2,@(4,r15)\n"
"2:	mov.l	@(4,r4),r3\n"
"	mov.l	@(4,r15),r1\n"
"	cmp/hs	r3,r1\n"
"	bf	1b\n"
"	rts\n"
"	add	#8,r15\n");
// lo mismo con la pila en la RAM de la caché
extern void clr_ora(volatile u32 *l) asm("clr_ora");
__asm__(
"	.align 2\n"
"	.global clr_ora\n"
"clr_ora:\n"
"	mov	r15,r7\n"
"	mov.l	3f,r15\n"
"	sts.l	pr,@-r15\n"
"	bsr	clr\n"
"	nop\n"
"	lds.l	@r15+,pr\n"
"	rts\n"
"	mov	r7,r15\n"
"	.align 2\n"
"3:	.long	0x7C001000\n");

static int check(const char *what)
{
	int bad = 0;
	for (int i = 0; i < 256; i++) if (area[i] != 0) bad++;
	CHECK(what, bad, 0);
	return bad;
}

int main(void)
{
	int bad = 0;
	for (int i = 0; i < 256; i++) area[i] = 0x55;
#ifndef CCRVAL
#define CCRVAL 0x92B
#endif
	REG32(0xFF00001C) = CCRVAL;
	dc_puts("CCR 0x92B escrito\n");
	lims[0] = (u32)area; lims[1] = (u32)area + 256;
	clr_ora(lims);
	bad += check("borrado con la pila en la RAM de la cache");
	for (int i = 0; i < 256; i++) area[i] = 0x55;
	clr(lims);
	bad += check("borrado con la pila en la RAM principal");
	dc_puts(bad ? "DCTEST FAIL\n" : "DCTEST PASS\n");
	return 0;
}

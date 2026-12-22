! crt0.S: entrada de las pruebas sin sistema: pila, .bss a cero, main(), y al volver llama a
! la dirección de fin de prueba (0xA5FFFFF0 es la última palabra de la RAM principal sin caché? no: ver dc_test.h)
#define CAT1(a, b) a##b
#define CAT(a, b) CAT1(a, b)
#define C(x) CAT(__USER_LABEL_PREFIX__, x)   /* sh-elf antepone _ a los símbolos de C; sh4-linux no */
	.little
	.section .text.start
	.global _start
_start:
	mov.l	stack_top, r15
	mov.l	fpscr_v, r0
	lds	r0, fpscr
	mov.l	bss_s, r0
	mov.l	bss_e, r1
	mov	#0, r2
1:	cmp/hs	r1, r0
	bt	2f
	mov.l	r2, @r0
	bra	1b
	add	#4, r0
2:	mov.l	main_p, r0
	jsr	@r0
	nop
	mov.l	exit_p, r1
	jsr	@r1
	mov	r0, r4
3:	bra	3b
	nop
	.align 2
stack_top:	.long	0x8D000000
bss_s:		.long	__bss_start
bss_e:		.long	__bss_end
main_p:		.long	C(main)
exit_p:		.long	C(dc_exit)
#if defined(__SH4_SINGLE_ONLY__) || defined(__SH4_SINGLE__)
fpscr_v:	.long	0x00040001	! PR=0: precisión simple por defecto
#else
fpscr_v:	.long	0x000C0001	! -m4: el compilador espera PR=1 y cambia a simple con PR
#endif

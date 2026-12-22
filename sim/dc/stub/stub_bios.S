! stub_bios.S: arranque mínimo propio (GPL-3) para correr programas sin la BIOS de Sega: deja el SH-4 en modo
! privilegiado con interrupciones enmascaradas, pila al final de la RAM principal, FPSCR como lo deja la BIOS y salta
! al punto de entrada (con las cachés encendidas, CCR = 0x090D como KallistiOS) que el simulador escribe en ENTRY (offset 0xFC). No implementa llamadas al sistema de la BIOS.
	.little
	.text
	.global start
start:
	mov.l	ccr_addr, r1
	mov.l	ccr_val, r0
	mov.l	r0, @r1
	nop
	nop
	nop
	nop
	nop
	nop
	nop
	nop
	mov.l	sr_val, r0
	ldc	r0, sr
	mov.l	stack, r15
	mov.l	vbr_val, r0
	ldc	r0, vbr
	mov.l	fpscr_val, r0
	lds	r0, fpscr
	mov	#0, r4
	mov	#0, r5
	mov.l	entry, r0
	jmp	@r0
	nop
	.align	2
ccr_addr:	.long	0xFF00001C
ccr_val:	.long	0x0000090D
sr_val:		.long	0x600000F0
stack:		.long	0x8D000000
vbr_val:	.long	0x8C000000
fpscr_val:	.long	0x00040001
	.org	0xFC
entry:		.long	0x8C010000

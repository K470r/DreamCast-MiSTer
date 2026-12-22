! stub_bios.S: arranque mínimo propio (GPL-3) para correr programas sin la BIOS de Sega: deja el SH-4 en modo
! privilegiado con interrupciones enmascaradas, pila al final de la RAM principal, FPSCR como lo deja la BIOS y salta
! al punto de entrada (con las cachés encendidas, CCR = 0x090D como KallistiOS) que el simulador escribe en ENTRY
! (offset 0x1FC). Deja además los vectores de llamadas a la BIOS (0x8C0000B0-E0) apuntando a respuestas mínimas,
! para que KallistiOS arranque: sysinfo da 0 y un ID en ceros, flash y GD-ROM responden error (-1), fuente y sistema
! dan 0. No es una BIOS: no hay menú, disco ni flash.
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
	! vectores de la BIOS en la RAM principal (por P2, sin caché)
	mov.l	vec_base, r1
	mov.l	p_sysinfo, r0
	mov.l	r0, @(0x00, r1)		! B0 sysinfo
	mov.l	p_zero, r0
	mov.l	r0, @(0x04, r1)		! B4 fuente
	mov.l	p_fail, r0
	mov.l	r0, @(0x08, r1)		! B8 flash
	mov.l	r0, @(0x0C, r1)		! BC GD-ROM / misc
	mov.l	r0, @(0x10, r1)		! C0 GD-ROM 2
	mov.l	p_zero, r0
	mov.l	vec_e0, r1
	mov.l	r0, @r1			! E0 sistema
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
! respuestas de las llamadas a la BIOS (r7: función)
sc_sysinfo:
	mov	#3, r0
	cmp/eq	r0, r7
	bt	1f
	rts
	mov	#0, r0
1:	mov.l	p_id, r0
	rts
	nop
sc_fail:
	rts
	mov	#-1, r0
sc_zero:
	rts
	mov	#0, r0
	.align	2
id0:		.long	0, 0
p_id:		.long	id0
p_sysinfo:	.long	sc_sysinfo
p_fail:		.long	sc_fail
p_zero:		.long	sc_zero
vec_base:	.long	0xAC0000B0
vec_e0:		.long	0xAC0000E0
ccr_addr:	.long	0xFF00001C
ccr_val:	.long	0x0000090D
sr_val:		.long	0x600000F0
stack:		.long	0x8D000000
vbr_val:	.long	0x8C000000
fpscr_val:	.long	0x00040001
	.org	0x1FC
entry:		.long	0x8C010000

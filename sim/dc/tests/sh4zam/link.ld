/* como tests/bare/link.ld, con los constructores de C++ */
ENTRY(_start)
SECTIONS
{
	. = 0x8C010000;
	.text : { KEEP(*(.text.start)) *(.text*) }
	.rodata : { *(.rodata*) }
	.ctors : { . = ALIGN(4); ___ctors_ini = .; KEEP(*(SORT(.init_array.*))) KEEP(*(.init_array)) KEEP(*(.ctors*)) ___ctors_fin = .; }
	.data : { *(.data*) }
	. = ALIGN(32);
	__bss_start = .; ___bss_start = .;
	.bss : { *(.bss*) *(COMMON) }
	. = ALIGN(32);
	__bss_end = .; ___bss_end = .;
	/DISCARD/ : { *(.note*) *(.comment) *(.eh_frame*) *(.gcc_except_table*) *(.jcr) }
}

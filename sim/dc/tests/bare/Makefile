# Pruebas sin sistema operativo para el SH-4 del core. Usa sh-elf-gcc si existe (/opt/toolchains/dc/sh-elf), si no
# el compilador cruzado de Ubuntu (gcc-sh4-linux-gnu) en modo autónomo.
CC := $(shell command -v /opt/toolchains/dc/sh-elf/bin/sh-elf-gcc || echo sh4-linux-gnu-gcc)
MCPU := $(if $(findstring sh-elf,$(CC)),-m4-single,-m4)
CFLAGS := -ml $(MCPU) -O2 -ffreestanding -fno-builtin -nostdlib -fno-pic -fno-stack-protector -fno-math-errno -Wall
TESTS := hello cpu_alu cpu_fpu cpu_fpu_double video_fb aica_tone cache_wt
# relojes de cada instrucción de la FPU y comparación con el modelo del chip (docs/sh4zam.md): solo con sh-elf, porque
# cambian FPSCR a mano y el compilador de Ubuntu en -m4 lo cambia por su cuenta
ifneq ($(findstring sh-elf,$(CC)),)
TESTS += fpu_clk fpu_chip
endif
all: $(TESTS:%=%.elf) ../../stub/stub_bios.bin
fpu_chip.elf: CFLAGS += -idirafter min
%.elf: %.c crt0.S dc_test.h link.ld
	$(CC) $(CFLAGS) -T link.ld -Wl,--build-id=none -o $@ crt0.S $< -lgcc
../../stub/stub_bios.bin: ../../stub/stub_bios.S
	$(CC) -ml $(MCPU) -nostdlib -Wl,-Ttext=0xA0000000 -Wl,--build-id=none -o /tmp/stub_bios.elf $< && $(subst gcc,objcopy,$(CC)) -O binary -j .text /tmp/stub_bios.elf $@
clean:
	rm -f *.elf

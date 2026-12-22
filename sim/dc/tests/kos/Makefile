# Pruebas con KallistiOS (necesita KOS compilado: source $KOS_BASE/environ.sh). Cada .c da un .elf con el mismo nombre.
TESTS := kos_init ta_scene
all: $(TESTS:%=%.elf)
ifdef KOS_BASE
include $(KOS_BASE)/Makefile.rules
%.elf: %.c
	kos-cc -o $@ $<
else
%.elf:
	@echo "KallistiOS no está configurado (source environ.sh): no se compilan las pruebas de tests/kos"
endif
clean:
	rm -f *.elf

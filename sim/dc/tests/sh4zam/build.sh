#!/bin/bash
# build.sh: compila las pruebas de sh4zam (github.com/gyrovorbis/sh4zam, MIT) para el simulador, sin sistema operativo.
# sh4zam no va en este repo: SHZ=carpeta de un clon con el submódulo test/cglm (run.sh lo baja en la versión probada).
#   SHZ=... CROSS=/opt/toolchains/dc/sh-elf/bin/sh-elf- OUT=carpeta ./build.sh [suite...]
#   BACKEND=sw   sus rutinas genéricas de C, sin FIPR, FTRV, FSCA ni FSRRA escritas a mano (para separar el arnés de la CPU)
#   CASOS=n-m    solo los casos n a m de la suite, desde 0
#   SALTA=casos  los que deja fuera; por defecto memcpy, memmove y memset: miles de copias comprobadas byte a byte, más
#                de 20 minutos cada uno en el simulador
#   FPSCR=0x...  modo de la FPU (por defecto 0x00040000)
set -e
S=$(cd "$(dirname "$0")" && pwd)
: ${SHZ:?SHZ=carpeta del clon de sh4zam}
CROSS=${CROSS:-/opt/toolchains/dc/sh-elf/bin/sh-elf-}; OUT=${OUT:-$S/obj}; BACKEND=${BACKEND:-sh4}; SALTA=${SALTA-memcpy memmove memset}
mkdir -p $OUT
F="-ml -m4-single-only -O3 -DNDEBUG -ffunction-sections -fdata-sections -fno-pic -fno-math-errno -fno-exceptions -fno-asynchronous-unwind-tables -DSHZ_DISABLE_BENCHMARKS -DSHZ_TLS_MODEL=0 -DDCRUN_FPSCR=${FPSCR:-0x00040000}"
[ $BACKEND = sw ] && F="$F -DSHZ_BACKEND=SHZ_SW"
I="-I$S/shim -I$S/../bare -I$SHZ/include -I$SHZ -I$SHZ/test/cglm/include"
rm -f $OUT/lib_*.o
${CROSS}gcc $F -c -o $OUT/crt0.o $S/../bare/crt0.S
${CROSS}g++ $F $I -std=gnu++23 -fno-rtti -fno-builtin -c ${CASOS:+-DDCRUN_FIRST=${CASOS%-*} -DDCRUN_LAST=${CASOS#*-}} "-DDCRUN_SALTA=\"$SALTA\"" -o $OUT/dcrun.o $S/shim/dcrun.cpp
for f in $SHZ/source/$BACKEND/*.c $SHZ/source/$BACKEND/*.s $SHZ/source/shz_version.c; do
	[ -f $f ] || continue
	${CROSS}gcc $F $I ${GCCX} -std=gnu17 -c -o $OUT/lib_$(basename $f | tr . _).o $f
done
if [ ! -f $OUT/libcglm.a ]; then        # las llamadas glmc_ que usan algunas suites
	mkdir -p $OUT/cglm; ls $SHZ/test/cglm/src/*.c | xargs -P 4 -I{} sh -c "${CROSS}gcc $F -w -I$SHZ/test/cglm/include -c -o $OUT/cglm/\$(basename {} .c).o {}"
	${CROSS}ar rcs $OUT/libcglm.a $OUT/cglm/*.o
fi
L="$@"; [ -z "$L" ] && L="scalar trig vector quat xmtrx matrix mem complex"
for t in $L; do
	O=-O3; [ $t = xmtrx ] && O=-O2      # con -O3 a GCC 14 no le alcanzan los registros en benchmark_measure() de esta suite
	${CROSS}g++ $F $O $I -std=gnu++23 -fno-rtti -include shz_pre.h -c -o $OUT/$t.o $SHZ/test/shz_${t}_test_suite.cpp
	${CROSS}g++ $F -nostartfiles -T $S/link.ld -Wl,--gc-sections -Wl,--build-id=none -Wl,-z,muldefs -Wl,--no-warn-rwx-segments -o $OUT/$t.elf $OUT/crt0.o $OUT/$t.o $OUT/dcrun.o $OUT/lib_*.o $OUT/libcglm.a -lm -lc -lgcc
	echo "listo: $OUT/$t.elf"
done

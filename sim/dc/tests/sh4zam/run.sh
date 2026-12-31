#!/bin/bash
# run.sh [suite...]: corre las pruebas de sh4zam (github.com/gyrovorbis/sh4zam, MIT) en el SH-4 del core, en el simulador.
# Baja sh4zam en la versión probada si no está, compila cada suite sin sistema operativo (build.sh) y las reparte en
# JOBS procesos. Sin argumentos corre las cortas, que juntas cubren FIPR, FTRV, FSCA, FSRRA y FMAC (unos 4 minutos);
# "todas" añade escalares, complejos y memoria (de 1,5 a 7 minutos cada una).
#   SHZ=clon CROSS=prefijo OUT=carpeta JOBS=3 SIM=dcsim FPSCR=0x... ./run.sh [vector quat trig matrix xmtrx | todas]
S=$(cd "$(dirname "$0")" && pwd); D=$S/../..
COMMIT=afbf4efba7bbceeda4df91126a8566aff4ea8706
export SHZ=${SHZ:-$HOME/src/sh4zam} OUT=${OUT:-$S/obj}; SIM=${SIM:-$D/obj/dcsim}; JOBS=${JOBS:-3}
if [ ! -d $SHZ/test ]; then
	git clone -q https://github.com/gyrovorbis/sh4zam $SHZ && git -C $SHZ checkout -q $COMMIT && git -C $SHZ submodule update -q --init test/cglm || exit 1
fi
[ "$(git -C $SHZ rev-parse HEAD)" = $COMMIT ] || echo "aviso: sh4zam no está en $COMMIT (la versión probada)"
L="$@"; [ -z "$L" ] && L="vector quat trig matrix xmtrx"; [ "$L" = todas ] && L="vector quat trig matrix xmtrx scalar complex mem"
make -s -C $S/../bare ../../stub/stub_bios.bin ${CROSS:+CC=${CROSS}gcc} || exit 1
for t in $L; do echo $t; done | xargs -P $JOBS -I{} sh -c "OUT=$OUT/{} $S/build.sh {} > $OUT-{}.log 2>&1 || echo 'no compila: {} ($OUT-{}.log)'"
for t in $L; do echo $t; done | xargs -P $JOBS -I{} sh -c "mkdir -p $OUT/{}/out; cd $OUT/{}/out && $SIM --stub $D/stub/stub_bios.bin --exe $OUT/{}/{}.elf --fields 5000 --stats 0 --until DCTEST --max-exc 2000 --out . > run.log 2>&1"
mal=0
for t in $L; do
	r=$OUT/$t/out/run.log; f=0; k=0
	for c in $(sed -n 's/^SCIF.*: FAIL \([^ ]*\) .*/\1/p' $r); do f=$((f + 1)); grep -qx "$t $c" $S/conocidas.txt && k=$((k + 1)); done
	echo "$t: $(grep -o 'TOTAL.*' $r || echo 'NO TERMINÓ')$([ $k -gt 0 ] && echo " (conocidas del arnés: $k)")"
	grep -E "SCIF.*:   (falla|dio|desde)" $r | sed 's/^SCIF [^:]*: //'
	{ [ $f = $k ] && grep -q TOTAL $r; } || mal=1
done
[ $mal = 0 ] && echo "sh4zam: PASA" || { echo "sh4zam: FALLA"; exit 1; }

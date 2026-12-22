#!/bin/bash
# run_tests.sh [prueba...]: corre las pruebas por bloque (tests/bare/*.elf, y tests/kos/*.elf si existen) en el
# simulador con el arranque mínimo y busca "DCTEST PASS" en la salida serie. Resultado por prueba en tests/out/<prueba>/.
S=$(cd "$(dirname "$0")" && pwd)
FIELDS=${FIELDS:-60}     # tope; cada prueba termina sola al imprimir DCTEST
[ -x $S/obj/dcsim ] || $S/build.sh || exit 1
make -s -C $S/tests/bare >/dev/null || exit 1
[ -d $S/tests/kos ] && [ -f $S/tests/kos/Makefile ] && make -s -C $S/tests/kos >/dev/null 2>&1
LIST="$@"; [ -z "$LIST" ] && LIST=$(ls $S/tests/bare/*.elf $S/tests/kos/*.elf 2>/dev/null)
pass=0; fail=0; known=0
for e in $LIST; do
	[ -f "$e" ] || e=$(ls $S/tests/bare/$e.elf $S/tests/kos/$e.elf 2>/dev/null | head -1)
	[ -f "$e" ] || { echo "no existe la prueba"; continue; }
	n=$(basename $e .elf); o=$S/tests/out/$n; mkdir -p $o
	X=""; [ -f ${e%.elf}.args ] && X=$(cat ${e%.elf}.args)       # opciones propias de la prueba (p. ej. --after 6)
	( cd $o && $S/obj/dcsim --stub $S/stub/stub_bios.bin --exe $e --fields ${F_OVERRIDE:-$FIELDS} --stats 0 --until DCTEST --max-exc ${MAX_EXC:-2000} --out $o $X ${DCSIM_ARGS:-} > $o/run.log 2>&1 )
	t=$(grep -o ', [0-9.]* s (' $o/run.log | head -1 | tr -dc '0-9.')
	chk=${e%.elf}.check.py; extra=""
	if [ -f $chk ] && grep -q "DCTEST PASS" $o/run.log; then python3 $chk $o > $o/check.log 2>&1 || { extra="(la comprobación de imagen o sonido falló: $(tail -2 $o/check.log | head -1))"; sed -i 's/DCTEST PASS/DCTEST PASS (imagen mal)/' $o/run.log; }; fi
	xf=${e%.elf}.xfail
	if grep -q "DCTEST PASS$" $o/run.log; then echo "PASA   $n  (${t} s)$([ -f $xf ] && echo '  (estaba marcada como falla conocida: quitar el .xfail)')"; pass=$((pass+1));
	elif [ -f $xf ]; then echo "CONOCIDA $n  ($(cat $xf))"; known=$((known+1));
	else echo "FALLA  $n  (ver tests/out/$n/run.log) $extra"; grep -E "SCIF.*: FAIL" $o/run.log | sed 's/^/       /'; fail=$((fail+1)); fi
done
echo "$pass pasan, $fail fallan, $known fallas conocidas"
[ $fail = 0 ]

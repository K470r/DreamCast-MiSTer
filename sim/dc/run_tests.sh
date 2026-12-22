#!/bin/bash
# run_tests.sh [prueba...]: corre las pruebas por bloque (tests/bare/*.elf, y tests/kos/*.elf si existen) en el
# simulador con el arranque mínimo y busca "DCTEST PASS" en la salida serie. Resultado por prueba en tests/out/<prueba>/.
S=$(cd "$(dirname "$0")" && pwd)
FIELDS=${FIELDS:-4}
[ -x $S/obj/dcsim ] || $S/build.sh || exit 1
make -s -C $S/tests/bare >/dev/null || exit 1
[ -d $S/tests/kos ] && [ -f $S/tests/kos/Makefile ] && make -s -C $S/tests/kos >/dev/null 2>&1
LIST="$@"; [ -z "$LIST" ] && LIST=$(ls $S/tests/bare/*.elf $S/tests/kos/*.elf 2>/dev/null)
pass=0; fail=0
for e in $LIST; do
	n=$(basename $e .elf); o=$S/tests/out/$n; mkdir -p $o
	( cd $o && $S/obj/dcsim --stub $S/stub/stub_bios.bin --exe $e --fields ${F_OVERRIDE:-$FIELDS} --stats 0 --until DCTEST --out $o ${DCSIM_ARGS:-} > $o/run.log 2>&1 )
	t=$(grep -o ', [0-9.]* s (' $o/run.log | head -1 | tr -dc '0-9.')
	if grep -q "SCIF: DCTEST PASS" $o/run.log; then echo "PASA   $n  (${t} s)"; pass=$((pass+1));
	else echo "FALLA  $n  (ver tests/out/$n/run.log)"; grep -E "SCIF: FAIL" $o/run.log | sed 's/^/       /'; fail=$((fail+1)); fi
done
echo "$pass pasan, $fail fallan"
[ $fail = 0 ]

#!/bin/bash
# run_aprox_chip.sh: FSRRA y FSCA como las calcula el core (1/sqrt redondeado dos veces; la tabla de rtl/fsca_unit.sv)
# contra el modelo del chip de skmp, en el PC: las 16.777.216 mantisas de FSRRA y los 65.536 ángulos de FSCA. Unos 2 s.
set -e
S=$(cd "$(dirname "$0")" && pwd); B=${BDIR:-$(mktemp -d)}
gcc -O2 -I$S/ref/skmp_fpu -o $B/aprox_chip $S/aprox_chip.c -lm
$B/aprox_chip $S/../../rtl/fsca_quarter.hex

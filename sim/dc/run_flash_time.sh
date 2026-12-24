#!/bin/bash
# run_flash_time.sh FLASH: prueba dc_flash_time.sv con un volcado de la flash (el del dueño; nunca en el repositorio).
# Compara con tools/flash/dc_flash_time.py: la hora después de la flash, antes, sin hora, y la opción encendida después.
set -e
S=$(cd "$(dirname "$0")" && pwd)
F=${1:?falta la flash}
B=$(mktemp -d)
SECS=2429110200
python3 -I $S/../../tools/flash/dc_flash_time.py "$F" $B/want.bin $SECS > /dev/null
od -An -v -tx1 -w1 "$F" > $B/fl.hex; od -An -v -tx1 -w1 $B/want.bin > $B/want.hex
verilator --binary --timing -Wno-fatal -Wno-WIDTH --top-module tb_flash_time -Mdir $B/obj $S/../../rtl/dc_flash_time.sv $S/tb_flash_time.sv > $B/build.log 2>&1 || { tail -30 $B/build.log; exit 1; }
for m in 0 1 2 3; do $B/obj/Vtb_flash_time +flash=$B/fl.hex +want=$B/want.hex +secs=$SECS +mode=$m | grep -v "^- "; done
rm -rf $B

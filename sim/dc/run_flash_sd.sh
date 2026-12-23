#!/bin/bash
# run_flash_sd.sh FLASH: prueba dc_flash_sd.sv (la flash en la SD, boot1.vhd) con aw_nvram.sv y un volcado de 128 KB
# como imagen (el del dueño; nunca en el repositorio).
set -e
S=$(cd "$(dirname "$0")" && pwd)
F=${1:?falta la flash}
B=$(mktemp -d)
od -An -v -tx1 -w1 "$F" > $B/img.hex
verilator --binary --timing -Wno-fatal -Wno-WIDTH -Wno-MULTIDRIVEN --top-module tb_flash_sd -Mdir $B/obj $S/../../rtl/aw_nvram.sv $S/../../rtl/dc_flash_sd.sv $S/tb_flash_sd.sv > $B/build.log 2>&1 || { tail -30 $B/build.log; exit 1; }
$B/obj/Vtb_flash_sd +img=$B/img.hex | grep -v "^- "
rm -rf $B

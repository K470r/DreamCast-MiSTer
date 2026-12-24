#!/bin/bash
# run_vmu_sd.sh: prueba dc_vmu_sd.sv (el VMU del mando A en la SD, boot2.vhd) con tb_vmu_sd.sv.
set -e
S=$(cd "$(dirname "$0")" && pwd)
B=$(mktemp -d)
verilator --binary --timing -Wno-fatal -Wno-WIDTH -Wno-MULTIDRIVEN --top-module tb_vmu_sd -Mdir $B/obj $S/../../rtl/dc_vmu_sd.sv $S/tb_vmu_sd.sv > $B/build.log 2>&1 || { tail -30 $B/build.log; exit 1; }
$B/obj/Vtb_vmu_sd | grep -v "^- "
rm -rf $B

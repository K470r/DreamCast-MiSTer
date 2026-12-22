#!/bin/bash
# run_gdrom.sh: compila y corre tb_gdrom.sv (dc_gdrom.sv sin disco) con Verilator.
set -e
S=$(cd "$(dirname "$0")" && pwd)
B=$(mktemp -d)
verilator --binary --timing -Wno-fatal -Wno-WIDTH --top-module tb_gdrom -Mdir $B/obj $S/../../rtl/dc_gdrom.sv $S/tb_gdrom.sv > $B/build.log 2>&1 || { tail -30 $B/build.log; exit 1; }
$B/obj/Vtb_gdrom
rm -rf $B

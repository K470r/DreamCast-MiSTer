#!/bin/bash
# run_maple_vmu.sh: prueba holly_maple.sv con DREAMCAST y un VMU (tb_maple_vmu.sv).
set -e
S=$(cd "$(dirname "$0")" && pwd)
R=$S/../../rtl
B=$(mktemp -d)
verilator --binary --timing -Wno-fatal -Wno-WIDTH +define+DREAMCAST --top-module tb_maple_vmu -Mdir $B/obj $R/aw_pkg.sv $R/holly_maple.sv $S/tb_maple_vmu.sv > $B/build.log 2>&1 || { tail -30 $B/build.log; exit 1; }
$B/obj/Vtb_maple_vmu
rm -rf $B

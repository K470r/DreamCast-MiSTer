#!/bin/bash
# run_rtc.sh: compila y corre tb_rtc.sv (dc_rtc.sv) con Verilator.
set -e
S=$(cd "$(dirname "$0")" && pwd)
B=$(mktemp -d)
verilator --binary --timing -Wno-fatal -Wno-WIDTH --top-module tb_rtc -Mdir $B/obj $S/../../rtl/dc_rtc.sv $S/tb_rtc.sv > $B/build.log 2>&1 || { tail -30 $B/build.log; exit 1; }
$B/obj/Vtb_rtc
rm -rf $B

#!/bin/bash
# run_exts.sh: compila y corre con Verilator tb_exts.sv (el audio de CD en la mezcla del AICA, DREAMCAST).
set -e
S=$(cd "$(dirname "$0")" && pwd)
R=$S/../../rtl
B=$(mktemp -d)
F=$(grep -l "^package aw_pkg" $R/*.sv)
verilator --binary --timing -Wno-fatal -Wno-WIDTH -DDREAMCAST --top-module tb_exts -Mdir $B -I$R $F \
	$R/bram_be.sv $R/aica_*.sv $S/tb_exts.sv > $B/build.log 2>&1 || { grep -E "%Error" -A3 $B/build.log | head -30; exit 1; }
$B/Vtb_exts
rm -rf $B

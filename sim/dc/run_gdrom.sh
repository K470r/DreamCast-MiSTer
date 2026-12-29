#!/bin/bash
# run_gdrom.sh: compila y corre con Verilator las pruebas de dc_gdrom.sv: tb_gdrom.sv (sin disco) y tb_gdrom_disc.sv
# (con disco: TOC, 0x71, lectura por PIO y por DMA, audio de CD).
set -e
S=$(cd "$(dirname "$0")" && pwd)
R=$S/../../rtl
B=$(mktemp -d)
for t in tb_gdrom tb_gdrom_disc; do
	verilator --binary --timing -Wno-fatal -Wno-WIDTH --top-module $t -Mdir $B/$t $R/bram_be.sv $R/dc_gdrom.sv $S/$t.sv > $B/$t.log 2>&1 || { tail -30 $B/$t.log; exit 1; }
	$B/$t/V$t
done
rm -rf $B

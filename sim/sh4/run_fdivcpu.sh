#!/bin/bash
# run_fdivcpu.sh [options]: the new divider against the old one inside the SH-4 core, random FPU programs with interrupts
# (tb_fdivcpu.cpp on trace_top.sv with sh4_fdiv_ab.sv), a part on each processor. Build in $BDIR (default /tmp/fdivcpu).
S=$(cd "$(dirname "$0")" && pwd)
R=$S/../../rtl/sh4
B=${BDIR:-/tmp/fdivcpu}
mkdir -p $B
SRC="$(ls $R/*_pkg.sv) $R/../sh4_fpu.sv $R/../sh4_fvec.sv $(ls $R/*.sv | grep -v _pkg.sv) $S/sh4_fdiv_ab.sv"
[ -z "$NOBUILD" ] && {
verilator --cc --exe --build -j 0 -O3 --sv +define+SH4_FDIV_AB --timescale 1ns/1ps -Wno-fatal -Wno-lint -Wno-style \
	$S/hs3/verilator_waivers.vlt --top-module trace_top -Mdir $B/obj -CFLAGS "-O2 -I$S" \
	$SRC $S/trace_top.sv $S/tb_fdivcpu.cpp > $B/build.log 2>&1 || { grep -E '%Error|error' -A3 $B/build.log | head -40; exit 1; }; }
bad=0; ids=""
for ((k = 1; k <= $(nproc); k++)); do $B/obj/Vtrace_top -seed $k "$@" > $B/parte$k.txt 2>&1 & ids="$ids $!"; done
for i in $ids; do wait $i || bad=1; done
cat $B/parte*.txt; exit $bad

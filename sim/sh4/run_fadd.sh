#!/bin/bash
# run_fadd.sh [rev] [n]: the main unit of rtl/sh4_fpu.sv (FADD, FSUB, FMUL, FMAC, FLOAT, FTRC, FCMP/EQ, FCMP/GT) against
# the same unit at rev (default 692db73, the addition in 4 clocks) and FADD / FSUB against the PC's SSE addition, in round
# to nearest and toward zero, started by start and by go (tb_fadd.cpp). n tests per addition (a quarter for the others;
# default 2000000, about half a minute).
set -e
S=$(cd "$(dirname "$0")" && pwd)
R=$S/../..
REV=${1:-692db73}
B=${B:-/tmp/fadd_tb}
mkdir -p $B
git -C $R show $REV:rtl/sh4_fpu.sv | sed 's/^module sh4_fpu /module sh4_fpu_old /' > $B/sh4_fpu_old.sv
verilator --cc -O3 -Wno-fatal -Wno-WIDTH --top-module sh4_fpu --prefix Vnew -Mdir $B/new $R/rtl/sh4_fpu.sv $R/rtl/sh4_fvec.sv > $B/new.log 2>&1
verilator --cc -O3 -Wno-fatal -Wno-WIDTH --top-module sh4_fpu_old --prefix Vold -Mdir $B/old $B/sh4_fpu_old.sv $R/rtl/sh4_fvec.sv > $B/old.log 2>&1
make -s -C $B/new -f Vnew.mk OPT_FAST=-O2 > /dev/null
make -s -C $B/old -f Vold.mk OPT_FAST=-O2 > /dev/null
V=$(verilator --getenv VERILATOR_ROOT)/include
g++ -O2 -std=gnu++17 -msse2 -I$B/new -I$B/old -I$V -I$V/vltstd $S/tb_fadd.cpp $B/new/Vnew__ALL.a $B/old/Vold__ALL.a \
  $V/verilated.cpp $V/verilated_threads.cpp -o $B/tb_fadd -lpthread
$B/tb_fadd ${2:-2000000}

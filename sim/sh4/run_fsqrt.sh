#!/bin/bash
# run_fsqrt.sh [rev]: FSQRT and FSRRA of rtl/sh4_fpu.sv (DIVU, the divider unit) against the same unit at rev (default
# 90e52a6, the root one bit a clock) and against the PC's sqrtf (tb_fsqrt.cpp). Every mantissa of an odd and an even
# exponent, every exponent with 4096 mantissas, both signs, and the special values; about two minutes.
set -e
S=$(cd "$(dirname "$0")" && pwd)
R=$S/../..
REV=${1:-90e52a6}
B=${B:-/tmp/fsqrt_tb}
mkdir -p $B
git -C $R show $REV:rtl/sh4_fpu.sv | sed 's/^module sh4_fpu /module sh4_fpu_old /' > $B/sh4_fpu_old.sv
verilator --cc -O3 -Wno-fatal -Wno-WIDTH -GDIVU=1 --top-module sh4_fpu --prefix Vnew -Mdir $B/new $R/rtl/sh4_fpu.sv $R/rtl/sh4_fvec.sv > $B/new.log 2>&1
verilator --cc -O3 -Wno-fatal -Wno-WIDTH -GDIVU=1 --top-module sh4_fpu_old --prefix Vold -Mdir $B/old $B/sh4_fpu_old.sv $R/rtl/sh4_fvec.sv > $B/old.log 2>&1
make -s -C $B/new -f Vnew.mk OPT_FAST=-O2 > /dev/null
make -s -C $B/old -f Vold.mk OPT_FAST=-O2 > /dev/null
V=$(verilator --getenv VERILATOR_ROOT)/include
g++ -O2 -std=gnu++17 -msse2 -I$B/new -I$B/old -I$V -I$V/vltstd $S/tb_fsqrt.cpp $B/new/Vnew__ALL.a $B/old/Vold__ALL.a \
  $V/verilated.cpp $V/verilated_threads.cpp -o $B/tb_fsqrt -lpthread
$B/tb_fsqrt

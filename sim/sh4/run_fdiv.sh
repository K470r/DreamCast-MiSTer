#!/bin/bash
# run_fdiv.sh [step]: FDIV, FSQRT and FSRRA of rtl/sh4/sh4_fdiv.sv (the table and the multipliers) against the unit it replaced
# (rtl/sh4_fpu.sv with DIVU) and against the PC's SSE, both rounding modes (tb_fdiv.cpp), in as many parts as
# processors; step: only one mantissa in step. First it
# builds the table again (tools/sh4_fdiv/mktab.py, which proves its bound for every mantissa) and compares it, if numpy is there.
set -e
S=$(cd "$(dirname "$0")" && pwd)
R=$S/../..
B=${B:-/tmp/fdiv_tb}
mkdir -p $B
if python3 -I -c 'import numpy' 2>/dev/null; then
	python3 -I $R/tools/sh4_fdiv/mktab.py > $B/tab.sv && cmp $B/tab.sv $R/rtl/sh4/sh4_fdiv_tab.sv && echo "la tabla es la de mktab.py"
fi
verilator --cc -O3 -Wno-fatal -Wno-WIDTH --top-module sh4_fdiv --prefix Vnew -Mdir $B/new $R/rtl/sh4/sh4_fdiv.sv $R/rtl/sh4/sh4_fdiv_tab.sv > $B/new.log 2>&1 || { cat $B/new.log; exit 1; }
verilator --cc -O3 -Wno-fatal -Wno-WIDTH -GDIVU=1 --top-module sh4_fpu --prefix Vold -Mdir $B/old $R/rtl/sh4_fpu.sv $R/rtl/sh4_fvec.sv > $B/old.log 2>&1
make -s -C $B/new -f Vnew.mk OPT_FAST=-O2 > /dev/null
make -s -C $B/old -f Vold.mk OPT_FAST=-O2 > /dev/null
V=$(verilator --getenv VERILATOR_ROOT)/include
g++ -O2 -std=gnu++17 -msse2 -I$B/new -I$B/old -I$V -I$V/vltstd $S/tb_fdiv.cpp $B/new/Vnew__ALL.a $B/old/Vold__ALL.a \
  $V/verilated.cpp $V/verilated_threads.cpp -o $B/tb_fdiv -lpthread
cd $B
P=$(nproc); st=${1:-1}; ids=""
for ((k = 0; k < P; k++)); do ./tb_fdiv $k $P $st > parte$k.txt 2>&1 & ids="$ids $!"; done
bad=0; for i in $ids; do wait $i || bad=1; done
cat parte*.txt | sort | uniq | head -60
awk '/ pruebas, / { n[$1] += $2; a[$1] += $4; r[$1] += $8 } END { for (k in n) printf "TOTAL %s %d pruebas, %d distintas de antes, %d de la referencia\n", k, n[k], a[k], r[k] }' parte*.txt | sort
exit $bad

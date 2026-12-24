#!/bin/bash
# profundidad.sh top n file.sv ...: the logic depth (LUT6 levels, Yosys + ABC) to each register of module top, the
# deepest n, and the longest path. A quick check before a Quartus build (hours); see docs/tiempos.md for how the levels
# compare with Quartus's slack. Needs Yosys: "python3 -m pip install yowasp-yosys" (yowasp-yosys), or yosys in PATH.
# bram_be.sv is replaced by a stub (its read port a register, as the block RAM's). DREAMCAST is defined.
set -e
H=$(cd "$(dirname "$0")" && pwd)
top=$1; n=$2; shift 2
Y=$(command -v yosys || command -v yowasp-yosys)
T=$(mktemp -d)
fs=""
for f in "$@"; do
	b=$(basename "$f")
	[ "$b" = bram_be.sv ] && continue
	cp "$f" $T/$b; fs="$fs $b"
done
cp $H/bram_be_stub.sv $T/; fs="bram_be_stub.sv$fs"
python3 -I $H/prep.py $T/*.sv
cd $T
$Y -p "read_verilog -sv -DDREAMCAST $fs; synth -top $top -flatten -nofsm -noabc; abc -lut 6; opt_clean; write_json n.json; ltp -noff" > y.log 2>&1 || { tail -5 y.log; exit 1; }
python3 -I $H/niveles.py n.json $top $n
grep "Longest topological path" y.log
L=$(grep -n "Longest topological path" y.log | cut -d: -f1)
sed -n "$L,\$p" y.log | grep -o '^ *[0-9]*: \\[A-Za-z_][A-Za-z0-9_.]* \?\[\?[0-9]*\]\?\|ff: .*' | head -40
rm -rf $T

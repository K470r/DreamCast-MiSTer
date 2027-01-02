#!/bin/bash
# build.sh: compila el simulador de la máquina completa con Verilator.
#   ./build.sh            -> obj/dcsim         (rápido, sin ondas)
#   TRACE=1 ./build.sh    -> obj_trace/dcsim_trace (con ondas FST para GTKWave; más lento)
#   THREADS=n             hilos de Verilator (por defecto 1; medir con bench.sh)
#   MEM=snd|main|ddr      RAM de sonido en SDRAM (snd, como el core en la placa), principal en SDRAM, o todo en DDR3
#   SAVABLE=1             permite --save-at/--load (estados); por defecto encendido, SAVABLE= para apagarlo
#   VWAIVE=...            avisos de Verilator a ignorar (desde 2026-12-24 ya no hace falta ninguno; +define+AW_SNDRATE añade las trazas del sonido)
#   FDIV_AB=1             la división de la CPU nueva y la de antes a la vez (sim/sh4/sh4_fdiv_ab.sv); dcsim --fdiv antes|nueva
#                         dice de cuál toma la CPU el resultado y los relojes
#   BGQ_CHECK=1           comprueba en cada reloj de dibujo que el fondo registrado del PowerVR (holly_pvr.sv, bga_q y bgz_q) sea el
#                         directo; dice los relojes distintos al terminar
#   MEDIR=1               la versión para medir la velocidad (DC_MEDIR y DC_NO_VMU: la línea de números, sin el VMU)
#   MAP=dreamcast|compat  mapa de memoria (dreamcast: el core, con los macros de Dreamcast.qsf; compat: la rama
#                         Atomiswave de aw_sys.sv con sim/dc/compat/, sin GD-ROM ni mando de Dreamcast)
set -e
export PATH=/opt/verilator/bin:$PATH
S=$(cd "$(dirname "$0")" && pwd)
R=$S/../../rtl
MEM=${MEM:-snd}; MAP=${MAP:-dreamcast}; THREADS=${THREADS:-1}; SAVABLE=${SAVABLE-1}
case $MEM in snd) VD=+define+AW_SND_SDRAM; CD=-DAW_SND_SDRAM;; main) VD=+define+AW_MAIN_SDRAM; CD=-DAW_MAIN_SDRAM;; *) VD=; CD=;; esac
if [ "$MAP" = dreamcast ]; then
	# los macros de Dreamcast.qsf que tocan el RTL (como sim/dc/lint.sh)
	VD="$VD +define+DREAMCAST +define+SH4_ORA +define+CH2_YUV +define+SB_MMSEL1 +define+SH4_VER"; CD="$CD -DDC_MAP_DREAMCAST"; EXTRA="$R/dc_gdrom.sv $R/dc_vmu_sd.sv"
	# MEDIR=1: the speed-measuring build (branch claude/medir, docs/medir.md): the line of numbers, without the VMU
	if [ -n "$MEDIR" ]; then VD="$VD +define+DC_MEDIR +define+DC_NO_VMU"; CD="$CD -DDC_MEDIR"; EXTRA="$EXTRA $R/dc_medir.sv $R/dc_medir_ovl.sv"; fi
else EXTRA="$S/compat/aw_cart.sv $S/compat/aw_io.sv"; fi
[ -n "$FDIV_AB" ] && { VD="$VD +define+SH4_FDIV_AB"; CD="$CD -DDC_FDIV_AB"; EXTRA="$EXTRA $S/../sh4/sh4_fdiv_ab.sv"; }
[ -n "$BGQ_CHECK" ] && VD="$VD +define+PVR_BGQ_CHECK"
[ -n "$SAVABLE" ] && CD="$CD -DDC_SAVABLE"
if [ -n "$TRACE" ]; then B=$S/obj_trace; EXE=dcsim_trace; TR="--trace-fst --trace-structs --trace-depth ${TRACE_DEPTH:-99}"; CD="$CD -DDC_TRACE"; else B=${BDIR:-$S/obj}; EXE=dcsim; TR=""; fi
mkdir -p $B
SH4="$(ls $R/sh4/*_pkg.sv) $R/sh4_fpu.sv $R/sh4_fvec.sv $(ls $R/sh4/*.sv | grep -v _pkg.sv | tr '\n' ' ')"
cp $R/fsca_quarter.hex $B/
# discos CHD (hps/dc_disc.cpp) si está libchdr (Ubuntu: libchdr-dev); sin ella, solo GDI
if pkg-config --exists libchdr 2>/dev/null; then CHDC="-DDC_DISC_CHD $(pkg-config --cflags libchdr)"; CHDL="$(pkg-config --libs libchdr)"; else CHDC=""; CHDL=""; echo "sin libchdr: el simulador lee solo GDI"; fi
verilator --cc --exe --build -j ${VJ:-4} -O3 --sv $VD $TR ${SAVABLE:+--savable} --threads $THREADS --timescale 1ns/1ps \
	-Wno-fatal -Wno-lint -Wno-style -Wno-WIDTH -Wno-PINMISSING ${VWAIVE:-} \
	$S/../sh4/hs3/verilator_waivers.vlt -I$R --top-module tb_dc_top -Mdir $B -o $EXE \
	-CFLAGS "$CHDC -I$S/inc -I$S/../common -I$S/../../hps -O2 -std=c++17 $CD" -LDFLAGS "-lz ${TRACE:+-llz4} $CHDL" \
	$R/aw_pkg.sv $SH4 $R/afifo.sv $R/sh4_l2.sv $R/cpu_bridge.sv $R/aw_bus.sv $R/fsca_unit.sv \
	$R/holly_sb.sv $R/holly_ch2.sv $R/holly_maple.sv $R/holly_g2dma.sv $EXTRA \
	$R/bg_bias.sv $R/holly_pvr.sv $R/ta_fifo.sv $R/vram_snap.sv $R/dbg_log.sv $R/aw2d_lb.sv $R/aw2d_wcomb.sv $R/aw2d_core.sv \
	$R/aw2d_tex.sv $R/aw2d_fbw.sv $R/aw2d_rttw.sv $R/aw2d_scanout.sv \
	$R/bram_be.sv $R/aica_wcache.sv $R/aica_top.sv $R/aica_arm.sv $R/aica_intc.sv $R/aica_voices.sv $R/aica_vdp.sv \
	$R/aica_vstep.sv $R/aica_vregs.sv $R/aw2d_ddrarb.sv $R/sdram_main.sv $R/aica_sdram.sv $R/aw_nvram.sv $R/aw_sys.sv \
	$S/tb_dc_top.sv $S/dcsim.cpp $S/../../hps/dc_disc.cpp > $B/build.log 2>&1 || { grep -E "%Error|error:" -A3 $B/build.log | head -60; exit 1; }
echo "listo: $B/$EXE"

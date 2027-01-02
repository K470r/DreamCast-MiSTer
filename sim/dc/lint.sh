#!/bin/bash
# lint.sh: revisa con Verilator el sistema (aw_sys) y el top (emu) del core de Dreamcast con los macros de Dreamcast.qsf.
# Los avisos que se ignoran vienen del código heredado (NAOMI/Atomiswave) o del framework sys/, que Quartus acepta.
set -e
S=$(cd "$(dirname "$0")" && pwd)
cd $S/../..
R=rtl
SH4="$(ls $R/sh4/*_pkg.sv) $R/sh4_fpu.sv $R/sh4_fvec.sv $(ls $R/sh4/*.sv | grep -v _pkg.sv | tr '\n' ' ')"
FILES="$R/aw_pkg.sv $SH4 $R/afifo.sv $R/sh4_l2.sv $R/cpu_bridge.sv $R/aw_bus.sv $R/fsca_unit.sv $R/holly_sb.sv $R/holly_ch2.sv
 $R/holly_maple.sv $R/holly_g2dma.sv $R/dc_gdrom.sv $R/bg_bias.sv $R/holly_pvr.sv $R/ta_fifo.sv $R/aw2d_rttw.sv $R/vram_snap.sv
 $R/dbg_log.sv $R/aw2d_lb.sv $R/aw2d_wcomb.sv $R/aw2d_core.sv $R/aw2d_tex.sv $R/aw2d_fbw.sv $R/aw2d_scanout.sv $R/bram_be.sv
 $R/aica_wcache.sv $R/aica_top.sv $R/aica_arm.sv $R/aica_intc.sv $R/aica_voices.sv $R/aica_vdp.sv $R/aica_vstep.sv
 $R/aica_vregs.sv $R/aw2d_ddrarb.sv $R/sdram_main.sv $R/aica_sdram.sv $R/aw_nvram.sv $R/aw_sys.sv"
DEFS="+define+DREAMCAST +define+SH4_ORA +define+CH2_YUV +define+SB_MMSEL1 +define+SH4_VER +define+AW_SND_SDRAM +define+MISTER_DEBUG_NOHDMI"
# MEDIR=1: la versión para medir la velocidad (rama claude/medir): DC_MEDIR y DC_NO_VMU, con sus dos módulos
if [ -n "$MEDIR" ]; then DEFS="$DEFS +define+DC_MEDIR +define+DC_NO_VMU"; FILES="$FILES $R/dc_medir.sv $R/dc_medir_ovl.sv"; fi
WAIVE="-Wno-fatal -Wno-lint -Wno-style -Wno-WIDTH -Wno-BLKANDNBLK -Wno-MULTIDRIVEN -Wno-UNOPTFLAT -Wno-PROCASSWIRE"
B=$(mktemp -d)
echo '`define BUILD_DATE "000000"' > $B/build_id.v
echo "== aw_sys"
verilator --lint-only --sv $DEFS --timescale 1ns/1ps $WAIVE sim/sh4/hs3/verilator_waivers.vlt -I$R --top-module aw_sys $FILES
echo "== emu (top)"
verilator --lint-only --sv $DEFS --timescale 1ns/1ps $WAIVE sim/sh4/hs3/verilator_waivers.vlt -I$R -I$B -Isys --top-module emu \
	$FILES sim/dc/lint_stubs.sv rtl/dc_rtc.sv rtl/dc_flash_time.sv rtl/dc_flash_sd.sv rtl/dc_vmu_sd.sv sys/hps_io.sv sys/hq2x.sv sys/scandoubler.v sys/video_freak.sv sys/arcade_video.v \
	sys/video_cleaner.sv sys/gamma_corr.sv sys/scanlines.v Dreamcast.sv
echo "== emu: redes con dos manejadores (Verilator no las avisa; Quartus para con el error 10028)"
verilator --xml-only --xml-output $B/emu.xml --sv $DEFS --timescale 1ns/1ps $WAIVE sim/sh4/hs3/verilator_waivers.vlt -I$R -I$B -Isys \
	--top-module emu $FILES sim/dc/lint_stubs.sv rtl/dc_rtc.sv rtl/dc_flash_time.sv rtl/dc_flash_sd.sv rtl/dc_vmu_sd.sv sys/hps_io.sv \
	sys/hq2x.sv sys/scandoubler.v sys/video_freak.sv sys/arcade_video.v sys/video_cleaner.sv sys/gamma_corr.sv sys/scanlines.v Dreamcast.sv
python3 -I sim/dc/drivers.py $B/emu.xml
echo "== dc_gdrom (estricto)"
verilator --lint-only -Wall -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL --top-module dc_gdrom $R/dc_gdrom.sv $R/bram_be.sv
rm -rf $B
echo "lint OK"

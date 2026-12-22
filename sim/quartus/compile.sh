#!/bin/bash
# compile.sh [semilla]: compila Dreamcast.qpf con quartus_sh y escribe output_files/resumen.md con los recursos usados
# (ALM, bloques de RAM, DSP) frente al 5CSEBA6 y la holgura peor de cada reloj (setup y hold, modelo lento 85 °C).
# Sirve igual en la PC de Edwin con Quartus 17.0.2 instalado que en el runner de GitHub (.github/workflows/quartus.yml).
set -o pipefail
cd "$(dirname "$0")/../.."
SEED=${1:-1}
quartus_sh -t /dev/stdin <<TCL || true
project_open Dreamcast
set_global_assignment -name SEED $SEED
project_close
TCL
quartus_sh --flow compile Dreamcast 2>&1 | tee output_files_log.txt | grep -E "^(Info|Error|Critical Warning).*(Quartus Prime|error|Error|successful|ALM|Timing)" | tail -40
rc=${PIPESTATUS[0]}
mkdir -p output_files
{
	echo "## Quartus, semilla $SEED"
	echo
	if [ -f output_files/Dreamcast.fit.summary ]; then
		echo '```'; grep -E "Logic utilization|Total RAM Blocks|Total DSP|Total block memory|Total pins|Total registers" output_files/Dreamcast.fit.summary; echo '```'
	else echo "No llegó al ajuste (ver el log de la compilación)."; fi
	if [ -f output_files/Dreamcast.sta.summary ]; then
		echo; echo "Holgura peor por reloj (negativa = no cierra tiempos):"; echo '```'
		awk '/^Type/{t=$0} /^Slack/{print t" | "$0}' output_files/Dreamcast.sta.summary | sed 's/Type : //' | head -40; echo '```'
	fi
	[ $rc = 0 ] && echo "Compilación correcta." || { echo "La compilación falló:"; echo '```'; grep -E "^Error" output_files_log.txt | head -20; echo '```'; }
} > output_files/resumen.md
cat output_files/resumen.md
exit $rc

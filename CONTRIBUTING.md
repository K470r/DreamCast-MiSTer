# Cómo ayudar

Gracias por querer ayudar. Unas reglas cortas:

1. **Nunca BIOS, flash ni juegos.** Ni en commits, ni en issues, ni en PR, ni en artefactos de Actions: nada de
   `dc_boot.bin`, `dc_flash.bin`, `boot*.rom`, `boot*.vhd`, imágenes de discos (GDI, CHD, CDI, ISO, pistas) ni partes
   de ellos. `.gitignore` ya deja fuera los nombres más comunes; revisa igual lo que subes.
2. **Licencias.** El repositorio es GPL-3.0; el SH-4 derivado de HS3 es BSD-2. Solo código propio o con licencia
   compatible y su aviso. De código sin licencia, nada. Flycast (GPL-2) sirve solo como referencia de comportamiento.
3. **Documenta lo que cambias** en `docs/` (sobre todo `docs/ESTADO.md`) en el mismo commit, con lo que probaste.
4. **Prueba antes de proponer.** En `sim/dc/` hay pruebas de cada bloque (`run_*.sh`, `lint.sh`) y el simulador de la
   máquina entera. Para cambios de lógica, mide la profundidad con `tools/timing/profundidad/` (12 niveles de LUT o
   menos): el diseño está al límite de tiempos y de espacio.
5. **Un PR por tema**, contra `main`, diciendo qué cambia, cómo se probó (simulador, placa, semilla de Quartus) y qué
   se pierde si algo se quita.
6. **Probar juegos en la placa también ayuda:** cuenta el juego y su región, el formato de la imagen, qué se ve y qué
   no, y, con el programa MiSTer de la rama `claude/fase2-siguiente`, adjunta `logs/dreamcast_disc.log`.

Los temas abiertos están en el README ("En qué se puede ayudar") y en `docs/ESTADO.md`.

## How to help (English)

Never commit or attach BIOS, flash or game files (or parts of them). Contributions are GPL-3.0 (HS3-derived SH-4:
BSD-2); no code from unlicensed sources. Document changes in `docs/` in the same commit, test with `sim/dc/` and keep
logic depth at 12 LUT levels or less. One topic per PR against `main`, saying how it was tested. Game test reports
from real hardware are welcome, with the disc log from the `claude/fase2-siguiente` MiSTer binary.

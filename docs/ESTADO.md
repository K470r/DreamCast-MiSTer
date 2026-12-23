# Estado del core de Dreamcast (al 2026-12-23)

Este archivo junta todo lo hecho, lo decidido y lo pendiente, para que no se pierda nada. **Cada cambio en el repositorio
actualiza este archivo en el mismo commit.** Los detalles técnicos de cada tema están en `docs/dreamcast.md`; la
investigación inicial en `docs/investigacion-inicial.md`; el simulador en `sim/dc/README.md`.

**En el repositorio no hay ni habrá BIOS, flash ni juegos.** Cada quien usa sus propios volcados (ver "Archivos fuera de
git" al final).

## Resumen

- El core parte del de NAOMI de decoryah (SH-4 sobre HS3, PowerVR2 reducido, AICA, DDR3) con el Maple de Atomiswave,
  construido con la macro `DREAMCAST` (`Dreamcast.qsf`).
- **En el simulador** (Verilator, `sim/dc`) la BIOS real arranca sin excepciones: logo de Dreamcast (campo 160), fondo
  del menú (campo 410), y con el reloj y la flash en hora, el menú principal con sus cuatro iconos y la fecha (campo
  490). La pantalla de fecha y hora funciona con el mando simulado y la BIOS guarda la fecha en la flash; con esa
  flash el arranque siguiente y el que sigue a un reset del OSD van directo al menú (el modo fiel probado completo).
- **En Quartus 17.0.2 Lite** el core cabe (93-94 % de ALMs, 91 % de bloques de RAM, 76-79 % de DSP). Los tiempos fallan
  por poco en el reloj de la CPU (firmado a 73,6 MHz) y en el del sistema (81 MHz); da20a06 acorta las tres rutas que
  fallaban; medido, la CPU empeoró. Con 4bbe6af (el arreglo de sus rutas) la semilla 1 deja la CPU en −0,188 ns y el
  reloj de 81 MHz cumple (+0,341 ns); el arreglo siguiente (la decodificación del FPSCR llevada con cada etapa) está
  por medir.
- **Todavía no se probó en una placa MiSTer.**

## Fases

| Fase | Qué | Estado |
|---|---|---|
| 1 | Mapa de memoria de Dreamcast, flash con su máquina de comandos, GD-ROM que responde "sin disco", mando por Maple, tipo de cable, carga de boot0.rom/boot1.rom | Hecha (a991dcb y siguientes). La BIOS llega al menú en el simulador |
| 1b | Reloj del AICA con la hora de MiSTer; flash guardada en la SD; opción del OSD para la fecha | Hecha (aeb56b5, 95927f8, 120921a, 22f2f1c) y probada en el simulador: primer arranque, segundo arranque y reset del OSD |
| 1c | Cerrar tiempos en Quartus | En curso: con 4bbe6af la mejor semilla falla por 0,188 ns en la CPU; el arreglo siguiente, por medir |
| 2 | GD-ROM: controlador ATA/SPI en G1, DMA, imágenes CHD y GDI leídas en el HPS | Por empezar (plan en `docs/dreamcast.md`) |
| 3 | VMU y periféricos: VMU por Maple con su memoria en la SD, puertos 2 a 4 | Por empezar (plan en `docs/dreamcast.md`) |
| 4 | Rendimiento, HDMI y 31 kHz | Por empezar |

## Decisiones (con fecha y de quién)

- **2026-12-18, el dueño:** crear el repositorio privado (GPL-3), base NAOMI + Maple de Atomiswave, sin BIOS ni juegos;
  empezar por la fase 1. El repositorio es `K470r/DreamCast-MiSTer`.
- **2026-12-18, el dueño:** un simulador lo más completo posible (`sim/dc`, unido en el PR #1).
- **2026-12-22, el dueño:** compilar en su propio Quartus 17.0.2 Lite en Windows (la descarga de Quartus desde Intel
  no funciona en GitHub Actions ni en la máquina de trabajo).
- **2026-12-22, el dueño:** el reloj del AICA toma la hora de MiSTer.
- **2026-12-23, el dueño:** fecha **fiel por defecto**: el core no escribe la flash por su cuenta; lo que la BIOS escribe
  se guarda en la SD (`boot1.vhd`), así la BIOS pide la fecha una vez y luego arranca directo, como una consola con la
  pila buena. Escribir la hora de MiSTer en la flash queda como opción del OSD **"Date from MiSTer in flash"**, apagada
  por defecto.
- **2026-12-23, el dueño:** discos CHD (v5) y GDI leídos en el HPS (Main_MiSTer, con libchdr), que arma la tabla de pistas
  y entrega sectores; en la FPGA solo el controlador GD-ROM que ve la SH-4 (registros ATA en G1, comandos SPI,
  interrupciones, DMA), con el búfer de sectores en SDRAM o DDR3.
- **2026-12-23, el dueño:** VMU como dispositivo Maple en la FPGA; sus 128 KB en SDRAM o DDR3, cargados y guardados por
  el HPS en la SD; pantalla de 48x32 después; sin emular la CPU propia del VMU por ahora.
- **2026-12-23, el dueño:** que no se pierda nada: todo documentado en el repositorio (este archivo).

## Resultados del simulador (BIOS del dueño, cable RGB, sin disco)

| Prueba | Resultado | Captura (carpeta del proyecto) |
|---|---|---|
| Arranque | GD-ROM "sin disco" en el campo 152, logo en el 160 | `capturas/bios_logo_campo160.png` |
| Menú sin reloj | fondo del menú desde el campo 410 | `capturas/bios_menu_fondo_campo420.png` |
| Reloj en cero | pide fecha y hora (campo 570, 11/27/1998) | `capturas/bios_fecha_hora_campo570.png` |
| Reloj con la hora de MiSTer, flash de 1998 | igual pide la fecha (campo 590) | `capturas/bios_fecha_con_reloj_mister_campo590.png` |
| Reloj y flash con la misma hora | menú principal con iconos y 12/22/2026 16:50 (campo 490) | `capturas/bios_menu_iconos_campo490.png` |
| Hora de la flash 1 h, 2 días, 10 días antes del reloj | menú principal | |
| Hora de la flash 30 días antes del reloj | pide la fecha | |
| Fecha confirmada con el mando simulado | la BIOS escribe un bloque de configuración nuevo y su mapa en la flash, y arranca de nuevo | |
| Segundo arranque con esa flash, el reloj 1 h después de la fecha puesta | menú directo (campo 450) | `capturas/bios_segundo_arranque_flash_guardada_campo450.png` |
| Reset del OSD en el campo 500 (reloj y flash siguen) | la BIOS arranca de nuevo y va directo al menú (campo 940) | `capturas/bios_tras_reset_osd_campo940.png` |
| Regresión de da20a06 (CPU y PVR) | los 50 cuadros del arranque (campos 10 a 500) idénticos a los de antes | |
| Regresión de 4bbe6af (bit T de la CPU, marcas de la flash en la SD) | los 50 cuadros (campos 10 a 500) idénticos a los de antes, sin errores de las comprobaciones internas | |
| Regresión del FPSCR llevado con cada etapa | los 50 cuadros (campos 10 a 500) idénticos, sin errores (la comprobación nueva incluida) | |

Fallos conocidos del simulador y del core (del trabajo del simulador, PR #1): el SH-4 no tiene FPU de doble precisión
(frena el 3D de KallistiOS); el color se desvía hasta 7 niveles frente a Flycast; una franja oscura bajo el logo (zona
del texto de licencia) sin investigar; el sonido de arranque no se oyó en los campos 260-580.

## Quartus: resultados

Informes en la carpeta del proyecto, `quartus-2026-12-22/` (y `quartus-2026-12-22/semilla4/` las rutas de la semilla 4).

| Compilación | ALMs | RAM | DSP | CPU 73,6 MHz | Sistema 81 MHz |
|---|---|---|---|---|---|
| 98ad1a4 (semilla 5 del .qsf) | 38.967 (93 %) | 505 (91 %) | 85 | −0,914 ns (Fmax 69 MHz) | +0,434 ns |
| 05f7d70, semilla 1 | | | | −1,306 ns | −0,344 ns |
| 05f7d70, semilla 2 | | | | −0,590 ns | −0,225 ns |
| 05f7d70, semilla 3 | | | | −0,741 ns | −0,251 ns |
| 05f7d70, semilla 4 | 39.217 (94 %) | 505 (91 %) | 88 | −0,561 ns | −0,741 ns |
| da20a06, semilla 1 | | | | −0,858 ns (TNS −40,9) | −0,215 ns |
| da20a06, semilla 2 | | | | −0,719 ns (TNS −1,9) | −0,120 ns |
| da20a06, semilla 3 | | | | −0,993 ns (TNS −25,7) | −0,019 ns |
| da20a06, semilla 4 | | | | −1,513 ns (TNS −65,9) | −0,408 ns |
| 4bbe6af, semilla 1 | | | | −0,188 ns (TNS −0,3) | **+0,341 ns** |
| 4bbe6af, semilla 2 | | | | −0,155 ns (TNS −0,5) | −0,790 ns (TNS −4,0) |
| 4bbe6af, semilla 3 | | | | −0,435 ns (TNS −0,7) | −0,368 ns |
| 4bbe6af, semilla 4 | | | | −0,628 ns (TNS −33,8) | −0,434 ns |

El informe trae una sola esquina (lenta, 1100 mV, 100 °C). Hold, recuperación y lo demás cumplen. En NAOMI la misma CPU
varió de −0,69 a +0,44 ns solo con la semilla (`docs/naomi_origen.md`).

Rutas que fallaban, todas en código heredado y sensibles a la ubicación:

- CPU, primera compilación: la comparación de la dirección de salto predicha (`ifid_ptgt` contra los valores de
  reenvío) hasta la carga del registro IF/ID (`int_pipe.sv`), 9 niveles, 70 % cableado.
- CPU, semilla 4: el reenvío de operandos por los sumadores de ADDC/SUBC hasta el bit T (`r_t`).
- Sistema, semilla 4: el acierto de la caché de texturas de la PVR (`aw2d_tex.sv`, `cb_tag`) hasta la posición del
  recorrido (`wx` en `aw2d_core.sv`).

Arreglo da20a06 (sin cambiar la lógica, la técnica de los "carriles" que ya usaba el autor): la comparación de salto
como tercera entrada tardía de los carriles de avance; el bit T de ADDC/SUBC elegido en el registro como `t_mag`; la
posición del recorrido hecha con `cb_ready` en 1 y en 0 y elegida al final. Probado: las 122 pruebas de HS3 (que además
comparan cada reloj los carriles y el bit T contra la lógica original) y el arranque de la BIOS en el simulador con los
mismos cuadros que antes. **Medido el 2026-12-23** (`quartus-2026-12-23/semillas.txt`, cuatro semillas): el reloj del
sistema mejoró en las semillas 2 y 3 (−0,120 y −0,019 ns), pero la CPU empeoró en las cuatro y falla en muchas más rutas
(TNS hasta −65,9). Posibles causas: los ocho carriles y las selecciones en dos niveles (`rl_*_a`, con `keep`) agregan
lógica y alargan las rutas de `ma_complete` y `ex_data_req_accept`, que antes elegían en un solo LUT; o solo la
ubicación.

Rutas de la semilla 4 de da20a06 (`quartus-2026-12-23/semilla4/`, los seis informes de `rutas.tcl`), leídas el
2026-12-23:

- CPU, −1,513 ns: las peores siguen yendo del reenvío de operandos (`fwd_dep_b`, `fwd_lane_a/b`, `fwd_wbsel_a`,
  `mawb.gpr0_data`) por las dos cadenas de acarreo (`Add15`, `Add16`) hasta `t_ex_rest`, el carril (`t_pre_r`),
  `t_pre` y `r_t`. La sospecha de arriba no era: da20a06 hizo que `r_t_d` tomara `arith_t_value` al final
  (`t_ar_we`), pero `t_ex_rest_c` seguía empezando por `arith_t_value`, así que la ruta larga quedó en paralelo y con
  más lógica delante. Solo tres registros (`r_t`, su copia y `r_t_agu`).
- CPU, el segundo grupo: de `ifid.inst` a `ifid_ptgt` (el destino predicho que carga IF/ID), peor −0,840 ns, unos 55
  registros. Es la familia de la primera compilación (la carga de IF/ID depende de si la instrucción de ID sale). El
  informe no trae su detalle.
- Sistema, −0,408 ns: todas terminan en `dc_flash_sd|dirty[*]` (124), desde las peticiones de la PVR
  (`aw2d_core|lm_req`, `ta_fifo`) por el árbitro de la DDR3 (`rsel`), `aw_bus` (`w_take`) y `sram_wr` hasta el
  decodificador de las 256 marcas. El módulo nuevo de la flash en la SD colgaba sus marcas de esa ruta.

Arreglo (commit siguiente a 822e08f), exacto, sin cambiar lo que hace el core:

- `int_pipe.sv`: los carriles usan una copia de `t_ex_rest` sin el bit T del sumador (`t_ex_rest_t`, con `keep`).
  Donde `arith_t_we` está puesto en el carril elegido, `t_ar_we` también, y `r_t_d` toma `arith_t_value`, no `t_pre`.
  `t_ex` (el T que va a EX/MA) queda como estaba.
- `dc_flash_sd.sv`: `sram_wr` y el sector de `sram_wa` entran por un registro (`wr_q`, `wa_q`) y la marca es la última
  asignación del bloque, así gana sobre el borrado del sector que empieza a guardarse (una escritura en ese mismo reloj
  ya no se pierde).
- `tools/timing/rutas.tcl` escribe además `cpu_detalle_por_destino.txt` y `sys_detalle_por_destino.txt`: la ruta
  completa de la peor ruta hacia cada uno de los ocho peores destinos, para ver el detalle de `ifid_ptgt` la próxima vez.

Probado: las 122 pruebas de HS3 (comparan cada reloj `r_t_d` contra el orden original), los cinco casos de
`run_flash_sd.sh`, lint, y el arranque de la BIOS en el simulador contra los cuadros de antes (ver la tabla del
simulador: los 50 cuadros idénticos). **Medido el 2026-12-23** (`quartus-2026-12-23b/`): ver la tabla, la mejor
semilla de la CPU es la 2 (−0,155 ns) y la 1 (−0,188 ns) cumple el reloj de 81 MHz; el TNS de la CPU bajó de −65,9 a
−0,3 en tres de las cuatro semillas.

Rutas de la semilla 4 de 4bbe6af (`quartus-2026-12-23b/`, los ocho informes; el nuevo `cpu_detalle_por_destino.txt`
funcionó), leídas el 2026-12-23:

- CPU, −0,628 ns: las ocho peores llegan a IF/ID (`ifid.pc`, `ifid.pd.*`, `ifid_ptgt`, `fetch_pc`) desde `mawb.inst`,
  `ifid.inst` o `exma.fpu_dst`, y todas pasan por el mismo OR ancho (`WideOr124`: `id_hazard_early`, los riesgos de ID),
  luego `ex_complete_r` de un carril, `pair_serve_r`, la selección `rl_pair_serve_a` y `pair_serve_dat` (fanout 118).
  Cinco de las ocho salen de `mawb.inst[7]`: es `fpu_writes_fpscr`, que compara la instrucción entera de MA/WB (16 bits)
  con FSCHG y FRCHG y entra a `id_hazard_early` cuatro LUT antes de los carriles. Las otras: `fbg_names`/`st_fwd_d` (el
  riesgo de la FPU en segundo plano, desde `ifid.inst`) y `exma.fpu_dst`.
- Sistema, −0,434 ns: tres rutas en la caché de texturas de la PVR (`aw2d_tex`, de `laq` por `avail` y `o_en_lo`, fanout
  1264, a `c6`; y `cb_need_q` a `dcnt` por `w_hit`). Es código del autor ya ajustado y cumple en la semilla 1; se deja.

Arreglo (commit siguiente a 9f9fab5), exacto: `fpu_writes_fpscr` con sus dos comparaciones hechas en ID y llevadas con
el paquete (`fsc_dst`: `fpu_dst` es FPSCR; `fsc_chg`: la instrucción es FSCHG o FRCHG; campos nuevos en `idex_t`, `exma_t`
y `mawb_t`). `fpu_dst` y la instrucción pasan sin cambios de ID a WB (`fpu_op` sí cambia, y se sigue leyendo de cada
etapa), así que `fpu_writes_fpscr_q` es la misma función; la simulación la compara cada reloj con la original en las tres
etapas. En el riesgo de ID, cada etapa queda en un LUT (válido, `fpu_op` y los dos bits) en vez de la comparación de 16
bits. Probado: las 122 pruebas de HS3 y el arranque de la BIOS (que tiene 283 FSCHG y 143 FRCHG): los 50 cuadros
idénticos y ningún error de la comprobación nueva. Falta compilarlo y medirlo.

## Cómo compilar y medir en Windows

En la carpeta del proyecto (por ejemplo `C:\DreamCast-MiSTer`), después de `git pull`:

- Compilar normal: abrir `Dreamcast.qpf` en Quartus 17.0.2 Lite y compilar. El .rbf queda en `output_files\Dreamcast.rbf`.
- Varias semillas tras una sola síntesis (deja `output_files\semilla_N\` con resumen, informe y .rbf de cada una, y
  `output_files\semillas.txt` con los tiempos de todas):

  ```
  tools\timing\semillas.bat "C:\intelFPGA_lite\17.0\quartus\bin64" 1 2 3 4
  ```

- Las peores rutas de la última ubicación (la de la última semilla), sin volver a compilar, unos segundos. Deja seis
  archivos en `output_files\` (`cpu_*` y `sys_*`: peores rutas, rutas negativas, detalle):

  ```
  C:\intelFPGA_lite\17.0\quartus\bin64\quartus_sta -t tools\timing\rutas.tcl
  ```

  (`tools\timing\cpu_paths.tcl` hace lo mismo solo para la CPU.)

Quartus no está en el PATH de Windows: siempre con la ruta completa de `bin64`.

## Cómo probar el .rbf en un MiSTer

1. MiSTer DE10-Nano **con módulo de SDRAM** (la RAM de sonido vive ahí). Salida de video directa (DV1) o analógica a un
   CRT de 15 kHz; no hay escalador HDMI.
2. Copiar `Dreamcast.rbf` a `_Console` (o donde se carguen los cores) de la SD.
3. En `games/Dreamcast/` de la SD: `boot0.rom` = el volcado propio de la BIOS (`dc_boot.bin`, 2 MB) y `boot1.rom` = el de
   la flash (`dc_flash.bin`, 128 KB).
4. Modo fiel (por defecto): además una copia de la flash como `games/Dreamcast/boot1.vhd`. El core la carga en lugar de
   boot1.rom y guarda ahí lo que la BIOS escriba (la fecha, el idioma, los ajustes). Sin ese archivo nada se guarda.
5. OSD: "Video cable" (RGB por defecto), "Date from MiSTer in flash" (Off), "CPU clock" en su página (73,6 MHz por
   defecto), "Reset".
6. Sin disco, lo esperado es el logo, la pantalla de fecha y hora la primera vez, y el menú principal.

## Pruebas del repositorio

- `sim/dc/lint.sh`: revisión de todo el core con Verilator.
- `sim/dc/run_rtc.sh`: la conversión de la hora de MiSTer (`dc_rtc.sv`).
- `sim/dc/run_flash_time.sh <flash>`: la opción del OSD que pone la hora en la flash (`dc_flash_time.sv`).
- `sim/dc/run_flash_sd.sh <flash>`: la flash en la SD (`dc_flash_sd.sv`): montaje, guardado tras la pausa, al abrir el
  OSD, escrituras durante un guardado, imagen de solo lectura.
- `sim/dc/run_gdrom.sh`: el GD-ROM sin disco.
- `sim/sh4/run_hs3tb.sh`: las 122 pruebas de la CPU (con Verilator 5.020 hace falta cambiar `<=` por `=` en la línea 223
  de `sim/sh4/hs3/cpu_core_tb.sv`, solo en una copia).
- `sim/dc/dcsim`: la máquina completa (ver `sim/dc/README.md`). Opciones usadas aquí: `--bios`, `--flash`, `--cable rgb`,
  `--rtc s` (la hora de MiSTer, segundos desde 1950), `--flash-time` (la opción del OSD), `--maple guion` (el mando),
  `--reset-at n` (el reset del OSD), `--save-at n` / `--restore` (estados), `--dump n flash`.
- `tools/flash/dc_flash_time.py`: lista los bloques de configuración de una flash y pone una hora en el último.

## Pendiente

- Compilar y medir el arreglo del FPSCR (semillas 1-4 y `rutas.tcl`); si queda poco, probar más semillas; si no, el riesgo de la FPU en segundo plano (`fbg_names`) predecodificado.
- Primera prueba en una placa MiSTer.
- Franja oscura bajo el logo; sonido de arranque.
- FPU de doble precisión del SH-4; desvío de color frente a Flycast.
- Fase 2 (GD-ROM y lectura de discos en Main_MiSTer), fase 3 (VMU), fase 4.
- Probar el disco de prueba (GDI) cuando el GD-ROM lea discos.

## Archivos fuera de git

Todos en la carpeta del proyecto `dreamcast-fpga/` (fuera del repositorio; **nunca se suben a git**):

- `bios/`: el volcado de la BIOS y de la flash del dueño (`dc_boot.bin.gz`, `dc_flash.bin`).
- `discos/`: un disco de prueba (GDI en zip, homebrew) para la fase 2.
- `capturas/`: las capturas del simulador de la tabla de arriba.
- `quartus-2026-12-22/`: los informes de Quartus del dueño (y `semilla4/`); `quartus-2026-12-23/`: las semillas de da20a06 y `semilla4/` con sus seis informes de rutas; `quartus-2026-12-23b/`: las semillas de 4bbe6af (el `semillas.txt` trae las tres pasadas seguidas) y los ocho informes de su semilla 4.
- `Dreamcast_MiSTer.bundle`: respaldo completo del repositorio (git bundle, se actualiza con cada entrega).
- `investigacion-repos-2026-12-18.md`: las notas originales de la investigación (copiadas en `docs/investigacion-inicial.md`).

`.gitignore` excluye `bios/` y `*.bin`.

## Historial de commits (main)

| Commit | Qué |
|---|---|
| 4bc6e51 | Árbol inicial: NAOMI sin cartucho + Maple de Atomiswave |
| a991dcb | Fase 1: mapa, flash, GD-ROM sin disco, mando, cable, carga de la BIOS |
| 6a1cd4e | Prueba del GD-ROM sin disco |
| d1f47d5 | PR #1: el simulador de la máquina completa |
| 9b20642, cc3f391 | .gitignore; arreglos del simulador (SDRAM de sonido) |
| 98ad1a4, 8fb47b9 | Documentación: logo, menú, pantalla de fecha |
| aeb56b5, 95927f8 | Reloj del AICA con la hora de MiSTer (y que el reset no la pise) |
| 9bf6ee1, e2d629b, c8fd943, 05f7d70, 2fc76e1 | Herramientas de tiempos para Windows |
| 16f2fb1 | Plan de discos y VMU |
| 120921a | La hora de MiSTer en la flash (luego opción del OSD) |
| 22f2f1c | Modo fiel: la flash en la SD (boot1.vhd) |
| da20a06 | Tiempos: tres rutas acortadas |
| ccb4b4c | Este archivo y la investigación inicial en el repositorio |
| d0d340c, 822e08f | Modo fiel probado completo; semillas de da20a06 |
| 4bbe6af | Tiempos: el T del sumador fuera de los carriles; las marcas de la flash en la SD registradas; detalle por destino |
| 9f9fab5 | Regresión de 4bbe6af en el simulador |
| de30cb1 | Tiempos: la decodificación del FPSCR llevada con cada etapa |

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
  fallaban; medido, la CPU empeoró. Con 4bbe6af y de30cb1 (los arreglos de sus rutas) la mejor semilla deja la CPU en
  −0,164 ns y el reloj de 81 MHz cumple en otra (+0,126 ns). Con 8bf4eea (el error de dirección calculado aparte del
  sumador) la semilla 4 cumple todos los tiempos por primera vez (CPU +0,348 ns, sistema +0,082 ns; 2026-12-24).
- **Primera prueba en placa (2026-12-24)**: el .rbf de la semilla 2 de de30cb1 arranca en el MiSTer del dueño, por
  SCART RGB a un televisor CRT de 15 kHz. Se ven la carga de boot0.rom, el logo, la pantalla de fecha y hora
  (11/27/1998 00:00), el mando responde, la BIOS guarda la fecha y arranca de nuevo, y llega al menú con sus cuatro
  iconos y a "Please insert game disc". Encontró un error del reloj del AICA, ya corregido (ver "Primera prueba en
  placa").

## Fases

| Fase | Qué | Estado |
|---|---|---|
| 1 | Mapa de memoria de Dreamcast, flash con su máquina de comandos, GD-ROM que responde "sin disco", mando por Maple, tipo de cable, carga de boot0.rom/boot1.rom | Hecha (a991dcb y siguientes). La BIOS llega al menú en el simulador y en la placa (2026-12-24); falta la animación de arranque |
| 1b | Reloj del AICA con la hora de MiSTer; flash guardada en la SD; opción del OSD para la fecha | Hecha (aeb56b5, 95927f8, 120921a, 22f2f1c, 8bf4eea) y probada en el simulador y en la placa (semilla 4 de 8bf4eea, 2026-12-24): el OSD no se bloquea y la fecha queda al reiniciar |
| 1c | Cerrar tiempos en Quartus | Cumple con 8bf4eea, semilla 4 (+0,348 ns CPU, +0,082 ns sistema, 2026-12-24); el margen del sistema es poco |
| 2 | GD-ROM: controlador ATA/SPI en G1, DMA, imágenes CHD y GDI leídas en el HPS | En curso en la rama `claude/fase2` (2026-12-24): lector con TOC, 0x71, lectura PIO y DMA, audio de CD, GDI y CHD, soporte para Main_MiSTer; el disco de prueba arranca hasta su título en el simulador. La compilación del 2026-12-24 falló los tiempos del sistema (−7,7 ns): caminos largos del GD-ROM, acortados (ver "Tiempos de la fase 2"); falta confirmarlo con una semilla y probar en la placa. Detalle en `docs/fase2-gdrom.md` |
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
  pila buena. Escribir la hora de MiSTer en la flash queda como opción del OSD **"MiSTer time to flash"** (antes "Date from MiSTer in flash") (quitada en la v0.3, 2026-12-30), apagada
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
| Regresión del gemelo del error de dirección y del reloj corregido | los 50 cuadros idénticos, sin errores | |
| Fecha confirmada con el reloj corregido (flash original, reloj 2026-12-24 00:35) | la BIOS escribe las dos mitades del reloj y, tras reiniciar, el menú muestra 11/27/1998 00:00 (campo 1100) | `capturas/bios_menu_fecha_puesta_campo1100.png` |
| Segundo arranque con esa flash y el reloj corregido | los 50 cuadros iguales a los de antes: menú directo | |
| Lector ocupado un segundo tras el reset (rama claude/arranque) | animación de arranque completa como en Flycast: gris en el 150, bola, letras (300), espiral (450), fundido (600), negro (640) | `capturas/arranque_animacion_campo180.png`, `_campo300`, `_campo450`, `_campo600` |
| Lo mismo con la flash original (pide la fecha) | la animación y después la pantalla de fecha (campo 700) | `capturas/arranque_fecha_tras_animacion_campo700.png` |

Fallos conocidos del simulador y del core (del trabajo del simulador, PR #1): el SH-4 no tiene FPU de doble precisión
(frena el 3D de KallistiOS); el color se desvía hasta 7 niveles frente a Flycast; una franja oscura bajo el logo (zona
del texto de licencia) sin investigar. El sonido de los arranques medidos antes del 2026-12-24 estaba mal en el
simulador (ver "Animación y música de arranque"). Hasta 34754f2 (rama `claude/fase2`) las lecturas de la RAM de la caché de
operandos del SH-4 (CCR.ORA, 0x7C000000) no se respondían en el Dreamcast y el SH-4 se detenía: la BIOS no las usa,
pero el arranque de un disco sí (`docs/fase2-gdrom.md`); main lo tendrá al unir la fase 2. La prueba `cpu_fpu`
compilada con el gcc de Ubuntu (`sh4-linux-gnu`, `-m4`, doble precisión) se reinicia en bucle; con `sh-elf-gcc
-m4-single` no.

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
| de30cb1, semilla 1 | | | | −0,164 ns (TNS −0,9) | −0,081 ns |
| de30cb1, semilla 2 | | | | −0,184 ns (TNS −0,7) | −0,005 ns |
| de30cb1, semilla 3 | | | | −0,245 ns (TNS −1,2) | **+0,126 ns** |
| de30cb1, semilla 4 | | | | −0,336 ns (TNS −2,6) | −0,167 ns |
| 8bf4eea, semilla 1 | | | | −0,307 ns | −0,586 ns |
| 8bf4eea, semilla 2 | | | | **+0,192 ns** | −0,174 ns |
| 8bf4eea, semilla 3 | | | | **+0,087 ns** | −0,235 ns |
| 8bf4eea, semilla 4 | | | | **+0,348 ns** | **+0,082 ns** (cumple todo) |
| claude/fase2 (RTL de 8511d2d), semilla 1 | | | | −0,600 ns (TNS −8,5) | **−7,742 ns (TNS −4091,9)** |
| claude/fase2 (RTL de 8511d2d), semilla 2 | | | | −0,010 ns (TNS −0,01) | **−8,117 ns (TNS −4541,6)** |
| claude/fase2, semillas 3 y 4 | | | | detenidas por Edwin | (sin informes de rutas) |
| 52b9413, semilla 2 | **no cabe**: 42.242 ALM de 41.910 (101 %), 4.264 LAB de 4.191 | | 95 | — | — |
| 6b62a0e (recorte), semilla 2 | **no cabe**: 41.835 ALM de 41.910, 4.226 LAB de 4.191; M10K 531 de 553 | | 95 | — | — |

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
idénticos y ningún error de la comprobación nueva. **Medido el 2026-12-24** (`quartus-2026-12-24/`, ver la tabla): la CPU
falla en las cuatro semillas entre −0,164 y −0,336 ns, con TNS de −0,7 a −2,6 (antes hasta −33,8); el reloj de 81 MHz
cumple en la semilla 3 y en la 2 le faltan 0,005 ns.

Rutas de la semilla 4 de de30cb1 (`quartus-2026-12-24/`, los ocho informes), leídas el 2026-12-24:

- CPU, −0,336 ns: de `mawb.valid` (WB que escribe un registro) por el reenvío de ID (`wb0_we_opa`, `wb_hit_a`,
  `src_dob_a`, la selección de la fuente A) a `agu_base_q` (la base del AGU que carga ID). Código del autor ya ajustado
  ("fit4 mawb.valid -> src_b class"); queda como candidato siguiente.
- CPU, −0,245 ns: de `ma_seq|second_access_agu` por la selección de operandos del AGU, la celda baja del sumador (`Add0`,
  sumout), `address_error`, `early_ex_fault` y `early_d_req_base` hasta `ex_complete_r` de un carril, `t_pre_r` y
  `r_t`/`r_t_agu`. El error de dirección solo mira los dos bits bajos de la suma, pero salían de la cadena de acarreo.
- CPU, −0,006 ns: `ifid.inst` a `ifid.pc` (la carga de IF/ID), casi resuelta.
- Sistema, −0,167 ns: rutas del autor en la PVR (`aw2d_core|ctl` a la RAM de `aw2d_tex`; `emu|hold` por `nv_own` y el
  árbitro a `n_rq`; `rq_wp` a `rsel`); cumple en la semilla 3. Se deja.

Semillas de 8bf4eea (`quartus-2026-12-24b/`, quinto bloque de `semillas.txt` y los informes de la semilla 4; el dueño
hizo `git pull` la noche del 2026-12-23, así que es 8bf4eea, sin la animación de c9e4e47; faltan los dos
`detalle_por_destino`), leídas el 2026-12-24: la semilla 4 cumple en todos los relojes (setup, hold, recovery, removal,
ancho de pulso; los informes de rutas negativas dicen "Nothing to report"). Lo más justo:

- Sistema, +0,082 ns: en `dc_flash_sd` de las marcas de sectores sucios (`dirty[27]`, `dirty[106]`, `dirty[24]`...) a
  `i[3]`, `i[4]` y `dirty[58]`: el OR de las 256 marcas y el codificador de prioridad del primer sector sucio, en el
  mismo reloj que la elección del sector, su borrado y la puesta a cero de `i`. Después la PVR (`sr_bg_v` a `rdcnt`,
  +0,307) y CH2 (`yph` a `fw_addr`, +0,342).
- CPU, +0,348 ns: `fpscr_r[20]` a `ifid.pc[5]`; después las escrituras del tag de la caché de operandos (+0,378).

Arreglo de la ruta de `dirty[]` (rama `claude/fase2`, entra en la compilación siguiente): `any_dirty` y `first_dirty`
salen de registros en dos pasos (16 grupos de 16 marcas, luego el primer grupo), dos relojes después de la marca. No
cambia lo que se guarda: un sector se elige a lo sumo cada pocos miles de relojes y entre tanto las marcas solo se
ponen. `sim/dc/run_flash_sd.sh` con la flash del dueño: todo bien (montaje, guardado tras la pausa y al abrir el OSD,
escrituras durante un guardado, solo lectura).

Arreglo (commit siguiente a 60de64f), exacto: un gemelo de los dos bits bajos de la suma del AGU (`ea_lo`, con `keep`),
hecho con las mismas entradas que `agu.sv` (la base o el PC de búsqueda según `i_USE_BASE`; el sumando cuando `en`, si
no el +2 del PC de búsqueda en el bit 1; `en` = `i_EN_MODE[0]` porque `i_R_T` es 0) pero con dos XOR en vez de la cadena
de acarreo, como el gemelo de índice de caché que ya tenía el autor. `address_error` lo usa en vez de
`effective_addr[1:0]`. La simulación compara `ea_lo` con la suma del AGU cada reloj. Probado: las 122 pruebas de HS3 y
el arranque de la BIOS: los 50 cuadros idénticos y sin errores de la comprobación nueva. Falta compilarlo y medirlo.

## Tiempos de la fase 2 (2026-12-24)

Edwin compiló `claude/fase2` (el RTL de 8511d2d: GD-ROM con disco, CDDA, avance del DMA) con `semillas.bat` el
2026-12-24. El reloj del sistema (81 MHz) falló por mucho en las semillas 1 y 2 (−7,742 y −8,117 ns, cientos de puntos
finales); la CPU casi cumple; hold bien. Detuvo la compilación en la semilla 3, así que no hay informes `sys_` de esa
pasada (`rutas.tcl` necesita el resultado del fitter). Una falla así no la arregla ninguna semilla: es lógica
combinacional nueva demasiado larga.

**Cómo se buscó, sin Quartus:** la profundidad lógica de cada registro con Yosys y ABC en LUT de 6 entradas
(`tools/timing/profundidad/profundidad.sh`, abajo en "Cómo compilar y medir"), comparando cada módulo cambiado desde
8bf4eea (que cumplía) con su versión de 8bf4eea. Los niveles de Yosys cuentan también los sumadores como LUT, así que
exageran frente a Quartus (sus cadenas de acarreo son rápidas), pero sirven para comparar: la búsqueda del sector sucio
de la flash en la SD de 8bf4eea, que daba +0,082 ns en Quartus, mide 16 niveles; el camino de la fase 2, 28.

| Módulo | 8bf4eea | fase2 (8511d2d) | Arreglo (2026-12-24) |
|---|---|---|---|
| `dc_gdrom.sv` | 12 (`r_rdata`) | **28** (`r_rdata`), 27 `cd_more`, 20 `cd_end`, 16 `cd_cur`, 15 `rd_fad` | 12 (`msf_a2`, un sumador), el resto ≤ 11 |
| `dc_flash_sd.sv` | 16 (`first_dirty`, +0,082 ns en Quartus) | 16 | 7 |
| `aica_top.sv` (mezcla del CD) | — | producto, paneo y suma en un reloj; 4 sumandos en la mezcla | un producto o una suma por reloj; 3 sumandos |
| `holly_maple.sv` (rama claude/vmu) | 9 | 13–15 (dirección a la memoria sin registro) | 14 a un registro (dos sumadores) |
| `dc_vmu_sd.sv` (rama claude/vmu) | — | 16 (`first_dirty`) | 7 |

Las causas en el GD-ROM, ambas nuevas en la fase 2:

1. **La palabra del registro de datos** (`dword` → `r_rdata`): el desplazamiento (`dpos` + byte 2 del comando), luego
   `rbyte()` con una división y un resto entre 3 de 11 bits (los datos de seguridad, SPI 71), el estado, la posición y
   el tiempo en la pista (`pos_fad − pos_start`), todo en el reloj de la lectura. Ahora: los bytes de SPI 71 salen de
   una tabla (`SEC71`, los mismos 129 bytes), y la parte del desplazamiento, el desplazamiento y los dos bytes son
   registros (`radd`, `roff`/`roff1`, `rd_lo_c`/`rd_hi_c`); la lectura del registro de datos espera tres relojes en vez de
   dos (`dw`). `pos_fad` y `pos_elapsed` son registros.
2. **El comando SPI se ejecutaba en el reloj de su última palabra**, con las conversiones MSF (M × 4500 + S × 75 + F) de
   inicio y fin, `e == 0 ? leadout`, y las comparaciones `a < e`, `a < cd_end` en el mismo reloj. Ahora la última palabra
   pone el lector en BSY y un estado nuevo, `G_EXE`; los números se calculan en registros por pasos (`msf_a1/a2`,
   `msf_a`, `sp_a`, `sp_e0`, `sp_e`, `sp_ae`, `sp_aend`) y el comando corre seis relojes después. Un lector real
   también está ocupado tras recibir el paquete; la BIOS espera a que baje BSY (la prueba sin disco se cambió para
   esperarlo, como la BIOS: `tb_gdrom.sv`, `packet`). También se registran las longitudes de respuesta (`alloc`, `l40`,
   `lc0`, `b15`), la entrada de la tabla de pistas desde el HPS (un reloj tarde, con su desplazamiento ya calculado),
   la búsqueda de la pista de la posición (la entrada se lee un reloj antes de compararla) y si el sector siguiente del
   audio es el último (`nx_last`).

En el AICA, la entrada externa (CDDA) hacía en un reloj el producto del paneo y la suma al acumulador; ahora son seis
pasos (nivel, paneo, suma; izquierda y derecha) y la mezcla mono suma `exs`, la suma de ambos lados ya registrada. En
la flash en la SD y en el guardado del VMU, el codificador de prioridad de 16 (un bucle de `if`) se cambió por el bit
más bajo aislado (`x & -x`) y ORs (`low16`). En el Maple con VMU, la dirección a la memoria sale de un registro: el
acceso empieza un reloj después de entrar a su estado (`st_d`).

Pruebas después del arreglo: `run_gdrom.sh` (sin disco y con disco), `sim/aica/run_exts.sh`, `run_flash_sd.sh`,
`run_maple_vmu.sh`, `run_vmu_sd.sh`, todas bien; lint bien. El arranque completo del disco en el simulador: abajo.

**Para la próxima compilación:** una sola semilla primero (`tools\timing\semillas.bat "C:\intelFPGA_lite\17.0\quartus\bin64" 4`)
y `rutas.tcl`, para confirmar el arreglo antes de gastar cuatro.

## El ajuste de la fase 2 (2026-12-24)

La semilla 2 de 52b9413 no cupo: el Fitter acabó con los errores 170012 (4.264 LAB pedidos, 4.191 en el chip) y 11802
tras 37:55. Informes en la carpeta del proyecto, `quartus-2026-12-24c/` (`Dreamcast.map.rpt.gz` y `Dreamcast.fit.rpt.gz`).

- **Síntesis:** 39.462 ALM estimados, 59.311 ALUT, 36.072 registros, 95 DSP de 112 (85 el 22 de diciembre).
- **Fitter:** 42.242 ALM necesarios (101 %): 14.657 con LUT y registros, 22.622 solo LUT, 3.126 solo registros,
  1.120 de memoria (112 LAB de memoria, MLAB heredadas: el SH-4, `aw_bus`, `cpu_bridge`, `holly_ch2`...); 718 no
  aprovechables por límites de entradas del LAB. 63.128 ALUT de lógica contra 59.311 de síntesis: la duplicación de
  lógica y registros que el proyecto pide para los tiempos (`ROUTER_LCELL_INSERTION_AND_LOGIC_DUPLICATION`,
  `PHYSICAL_SYNTHESIS_COMBO_LOGIC`, `PHYSICAL_SYNTHESIS_REGISTER_DUPLICATION`, heredados del core de NAOMI) más el
  empaquetado difícil de un chip lleno. No se cambian: son los que dan los tiempos; `ALM_REGISTER_PACKING_EFFORT`
  (hoy MEDIUM) queda como opción si un día faltara poco.
- **Por módulo (síntesis, ALUT / registros):** `holly_pvr` 21.037 / 14.235, `sh4_cpu` 16.708 / 7.879, `aica_top` 8.106
  / 4.451 (1.173 propias), **`dc_gdrom` 2.114 / 1.158 y 4 DSP** (en 8bf4eea era el lector "sin disco"),
  **`dc_flash_sd` 1.373 / 473**, `aw2d_ddrarb` 1.104, `aw_bus` 871, OSD 868, `hps_io` 770, `sh4_l2` 739,
  `holly_ch2` 536, `holly_sb` 359, `holly_maple` 329, `dc_rtc` 182, `dc_flash_time` 167, `aw_nvram` 135. El 22 de
  diciembre (98ad1a4, sin flash en la SD ni lector con disco) el core cupo con 38.967 ALM (93 %): lo que creció es
  sobre todo lo propio del Dreamcast.

**Recorte (2026-12-24):**

1. `dc_gdrom.sv`: la tabla de pistas (inicio y control de 31 pistas, unos 870 registros con su elección de 31) en
   una RAM de bloque (`u_tk`, 32 × 32, leída un reloj antes por la búsqueda que ya esperaba un reloj); una sola copia
   de `rbyte()` (la lógica de los bytes de respuesta) que calcula el byte bajo y el alto en relojes alternos (la
   lectura del registro de datos espera cinco relojes en vez de tres). Yosys: 3.583 LUT y 1.185 registros, contra
   4.229 y 2.055 en 52b9413 y 3.883 y 1.614 en 844fb66 (que sí cupo); 11 niveles.
2. `dc_flash_sd.sv`: una marca por grupo de 8 sectores (4 KB, 32 marcas) en vez de una por sector (256): un grupo
   marcado guarda sus 8 sectores seguidos. Yosys: unos 1.100 LUT y 224 registros menos; 7 niveles.

Pruebas: `run_gdrom.sh` (sin y con disco), `run_flash_sd.sh`, lint: bien. El arranque completo del disco en el
simulador con el recorte del GD-ROM (corrida r1, de14da5, desde el encendido): 910 campos sin excepciones, 341 sectores
leídos, el programa del juego corre desde el campo 870 (PC 0x8C0100F0), como antes del recorte.

**6b62a0e, semilla 2 (2026-12-24): tampoco cupo** (informes en `quartus-2026-12-24d/`). Fitter 41.835 ALM (de 42.242),
4.226 LAB (de 4.264; sobran 35), 61.963 ALUT de lógica (de 63.128), M10K 531 de 553. Síntesis: 58.487 ALUT (de
59.311), 35.798 registros, 39.045 ALM estimados (de 39.462). Por módulo (ALUT propias de síntesis): `dc_flash_sd`
1.373 → 360, `dc_gdrom` 2.100 → 1.945, y módulos sin cambios variaron solos: `int_pipe` +116, `aw2d_core` +46,
`aw2d_lb` +41, `sh4_fvec` −73 (la síntesis no da siempre lo mismo con el resto cambiado; ver el vaivén de
`docs/sh4.md`). Del ajuste: 3.122 ALM llevan solo registros (sin lógica) y 708 ALM se pierden por los límites de
entradas de los LAB; la duplicación de lógica del Fitter añade unas 3.500 ALUT a las de síntesis.

**La meta:** 97 % o menos (unos 40.650 ALM), 1.200 menos que 6b62a0e. **Un paso de solo síntesis** para comparar antes
de gastar un ajuste (unos 40 minutos): `tools\timing\sintesis.bat "C:\intelFPGA_lite\17.0\quartus\bin64"` (unos
minutos); deja en `output_files\sintesis.txt` la estimación de ALM y el consumo de los módulos grandes. Referencias:
52b9413 39.462 ALM estimados (ajuste 42.242), 6b62a0e 39.045 (ajuste 41.835).

**Variante de empaquetado (rama `claude/fase2-area`):** `ALM_REGISTER_PACKING_EFFORT HIGH` en vez de MEDIUM, para meter
en ALM con lógica parte de los 3.122 ALM que hoy llevan solo registros. Es la palanca más grande que no quita nada. El
riesgo es de tiempos: con registros forzados junto a lógica ajena hay menos libertad de ubicación, y el reloj del
sistema solo tenía +0,082 ns en 8bf4eea; puede pedir otra semilla.

## El fallo de "Juego" con el disco metido en el menú (2026-12-29, rama `claude/fase2-juego`)

**Qué pasaba en la placa:** con la BIOS en el menú, "Load disc" y luego "Juego": fundido, unos 3 s en negro y de vuelta
al menú (`placa-2026-12-25/`). Con "Load disc" y luego "Reset" el juego arrancaba.

**Reproducido en el simulador** (`claude/fase2-siguiente` con `+define+DC_GDDBG`, corridas h1 a h4 en
`/tmp/dcrun`, fuera de git): `dcsim --gdi-at 950` mete el disco con el menú abierto; el lector gira, avisa "medio
cambiado" (6/28) y la BIOS lee el índice, los 7 primeros sectores de IP.BIN, el directorio y el icono del disco
(`0GDTEX.PVR`). El cursor del menú queda en "File" (el guion del mando necesita LEFT antes de A: `1076 0 LEFT`, `1090 0
A`). Tras "Juego": fundido, CCR = 0x929, la BIOS rehace 11, 70, 71, 14 y vuelve a leer los 7 sectores de IP.BIN; luego
2,7 s en negro (campos 1150 a 1310) y el menú otra vez, igual que en la placa.

**La causa:** con la traza de instrucciones y un volcado de la memoria: tras esa lectura la BIOS (su rutina en
0x8C0004F4) compara el código de la licencia del disco (IP.BIN + 0x300, 0x3400 bytes, por P1 con caché) con su propia
copia en la ROM (0xA0008000) y falla en el byte 0x33C0 (0x8C00B6C0). En ese punto la memoria, el disco y la ROM son
iguales: la CPU leyó un dato viejo de la caché de operandos. La BIOS había corrido su propio código en esa zona antes
de la lectura (PC 0x8C00B6BC en el campo 1170) y la DMA del GD-ROM escribe la memoria sin tocar la caché, como en el
chip. En el chip esa línea ya no está: con CCR.ORA, que la BIOS enciende, la caché de operandos es de 8 KB (la otra
mitad es la RAM de 0x7C000000) y su índice es {A13, 0, A11:5}. Nuestra caché ignoraba ORA y seguía con 16 KB, así que la
línea vieja sobrevivía. Tras un Reset la zona no tenía líneas viejas, por eso ese camino andaba.

**El arreglo** (`rtl/sh4/sh4_cache.sv`, `oc_index`): con ORA (y OIX en 0) la caché usa la mitad del chip; las entradas
128-255 y 384-511 no se usan. Los juegos ponen CCR = 0x0105 (sin ORA), así que para ellos no cambia nada. En el
simulador (corrida j1, desde cero): tras "Juego" la BIOS lee los 7 sectores, sigue con los otros 9 de IP.BIN, el
directorio y el programa del juego (`1NOSDC.BIN`, 0x143 sectores), como después de un Reset. Sale la licencia de SEGA (campo 1390,
`capturas/juego_caliente_licencia_campo1390.png`, fuera de git) y el juego corre desde el 1410 (PC en su código);
al campo 1500, 417 sectores leídos y ninguna excepción. Pruebas: `lint.sh` bien;
`run_tests.sh`: aica_tone, cache_wt, cpu_alu y hello pasan, cpu_fpu falla como antes (el gcc de Ubuntu,
"Resultados del simulador") y cpu_fpu_double es la falla conocida. Costo: una compuerta en el bit 12 del índice (la
lectura de las memorias de la caché con la dirección viva del cauce: va en el reloj de la CPU, que en 036fe39 semilla 3
tenía +0,051 ns).

## La versión 0.2 en el simulador (2026-12-30, rama `claude/v0.2`)

`claude/fase2-siguiente-vmu` (la licencia, el ahorro del texturizador tex-d y el VMU) más `claude/fase2-juego` (el
arreglo de "Juego") y la documentación de `main`. Con `+define+DC_GDDBG` (obj_v2):

- `lint.sh` bien; `run_gdrom.sh`, `run_maple_vmu.sh`, `run_vmu_sd.sh`, `run_rtc.sh`, `run_flash_sd.sh` y
  `run_flash_time.sh` (con la flash del dueño) pasan.
- Arranque normal con el disco y el VMU vacío (`--vmu-file`, corrida v2): lee IP.BIN (7 y 9 sectores), el directorio
  y `1NOSDC.BIN` como antes, la licencia en color en el campo 750, el programa del juego desde el 870 y "Presented by
  SEGA" en el 1000; 347 sectores, ninguna excepción (`capturas/v02_frio_licencia_campo750.png`,
  `capturas/v02_frio_presented_campo1000.png`, fuera de git).
- Con el disco metido en el menú y "Juego" (corrida v1, el guion `1076 0 LEFT`, `1090 0 A`): tras el fundido, los
  mismos sectores, la licencia en el campo 1400 y el juego corriendo desde el 1440; hasta el campo 1500 ninguna
  excepción.

Pasos para compilarla (una semilla) y qué probar en la placa: `docs/probar-v0.2.md`.

## La v0.2 compilada: la semilla 3 cabe pero no cumple los tiempos (2026-12-30)

El dueño compiló la semilla 3 de `claude/v0.2` (e85f862) en `C:\dc-v02`. Informes en
`quartus-2026-12-30-v02-semilla3/` (fuera de git: `Dreamcast.fit.rpt.gz`, `Dreamcast.fit.summary`,
`Dreamcast.sta.summary`, `semillas.txt`). **No se instala**: no cumple los tiempos.

| | 036fe39 (semilla 4, la v0.1) | v0.2 (semilla 3) |
|---|---|---|
| ALM | 40.411 (96 %) | 41.080 (98 %) |
| LAB usados | 4.181 de 4.191 | 4.190 de 4.191 |
| M10K | 533 | 534 de 553 |
| DSP | | 93 de 112 |
| ALUT de lógica / registros | 60.428 / 38.520 | 60.313 / 38.886 |
| Enrutado medio / pico | 56,0 % / 77,7 % | 57,2 % / 77,7 % |
| Holgura del sistema (81 MHz) | +0,159 (semilla 3) | **−1,683**, TNS −40,288 |
| Holgura de la CPU (73,6 MHz) | +0,051 (semilla 3) | **−0,271**, TNS −0,271 (un solo destino) |

Hold, recovery, removal y ancho de pulso en positivo.

**Dónde cambiaron los ALM** (`Fitter Resource Utilization by Entity`, la v0.1 es la semilla 4; entre semillas varía
algo):

- El texturizador (`u_pvr|u_core|u_tex`, el ahorro tex-d): 2.442 → 2.022, **−420**. Lo estimado eran hasta ~1.000;
  el resto de `holly_pvr` bajó otros ~150 (`u_core` −160 en total, `u_lb` −87): todo `holly_pvr` 14.513 → 14.276.
- El VMU: `holly_maple` 189 → 443 (**+255**) y `dc_vmu_sd` nuevo **218**: unos 470.
- La CPU: `sh4_cpu` 13.025 → 13.279 (+254), casi todo en el divisor de la FPU `u_fdiv` 580 → 825 (+245) sin cambiar
  su código; la caché 2.176 → 2.201 (+24, el arreglo de "Juego" es una puerta por bit del índice). Lo del divisor se
  atribuye al empaquetado con el chip lleno, sin comprobar.
- El resto, ±40 por módulo.

**Lo que dice la profundidad lógica** (`tools/timing/profundidad/`, Yosys, sin Quartus; 16 niveles ≈ +0,08 ns en el
reloj del sistema según la calibración de 2026-12-24): `holly_maple` nuevo 13 niveles (el de la v0.1, 11), su camino más
largo `st` → `raddr` → `m_addr_q`; `dc_vmu_sd` 7. Ninguno es un camino largo por sí solo (en la fase 2 de 2026-12-24
el fallo de −7,7 ns venía de 28 niveles en `dc_gdrom`). En la caché, el bit 12 del índice pasa de
`runx ? live : cur` a lo mismo con `& ~h`, que cabe en la misma LUT de 4 entradas.

**Lectura, sin confirmar:** con un LAB libre, el Fitter coloca peor y los caminos que ya iban justos (+0,159 y +0,051)
se alargan; además, el puerto de Maple hacia el árbitro de la DDR3 pasa ahora por el reparto con `dc_vmu_sd`
(`m_busy[10] || vsd_own`, `m_rvalid[10] && !vsd_own` y los mux de `m_rd`/`m_we`/`m_addr` en `aw_sys.sv`). Se confirma
con las rutas (`tools\timing\rutas.tcl`: `sys_detalle_por_destino.txt`, `sys_peores_rutas.txt`,
`cpu_detalle_por_destino.txt`), pedidas al dueño el 2026-12-30. El arreglo se elige con ellas y sin quitar funciones.

**Las rutas** (`quartus-2026-12-30-v02-semilla3/`, los ocho informes de `rutas.tcl`): todo lo que falla en el reloj del
sistema es del renderizador, nada del VMU. Las 15 peores van de la cola de dos píxeles del núcleo (`fbuv0`, `fb_rp`,
`fbuv1`) a `aw2d_tex|sv1` (−1,683 a −1,353) y de `ctl[40]` (la altura de la textura) a `sv0` (−0,863 a −0,622): 8 niveles
de lógica, el ajuste de la coordenada v (`iv1 = iv0 + 1`, el tope de `wrap` y su máscara) y luego la multiplicación por
el paso de fila de las texturas con paso (`sv = tv * c_tstride`, un bloque DSP de 3,9 ns), todo en un reloj. Antes de
tex-d tenía +0,5 ns: la síntesis física del Fitter partía esa cuenta; con tex-d no puede. Detrás, por debajo de −0,32,
rutas del núcleo (`wx[3]` → la carga de `ctl`, con 289 destinos; `a2` → las vías de la caché de texturas; `ctl[37]` →
la memoria de etiquetas; `bs` → `ezm`), de colocación con el chip lleno. En la CPU, un solo destino: `split_q` → `r_t`
(el bit T, 9 niveles, más de la mitad del retardo en el enrutado), −0,271; esa ruta va justa en todas las semillas de
la v0.1 (la semilla 1 de 036fe39 daba −0,093) y no cambió en la v0.2: no se toca.

## La v0.3: la multiplicación del texturizador en su propio reloj y sin "MiSTer time to flash" (2026-12-30, rama `claude/v0.3`)

Desde `claude/v0.2` (840a255):

- **`rtl/aw2d_tex.sv`, etapa F0b:** el ajuste de las coordenadas queda en F0 (registros `tu0a`..`tv1a`), y la
  multiplicación `sv0`/`sv1` pasa al reloj siguiente, desde esos registros; las demás salidas de F0 (`fu`, `fv`, las
  coordenadas, `f0_sb`, `f0_tex`, `f0_v`) esperan un reloj a su lado. Las dos etapas avanzan con `i_ready`, como F0
  antes, así que cada píxel llega a F1 un `i_ready` más tarde y nada más cambia; `busy` cuenta también la etapa nueva
  (`fa_v`), así que el núcleo sigue esperando al texturizador antes de cambiar los ajustes de textura. Son unos 140
  registros más (82 de la banda lateral, 40 de coordenadas, 16 de fracciones y 2 de validez) y ninguna lógica nueva.
- **Sin la opción del OSD "MiSTer time to flash"** (`dc_flash_time.sv`, 106 ALM en el ajuste de 036fe39), a pedido del
  dueño el 2026-12-30 ("podemos eliminar lo de setear el tiempo como lo habíamos pensado"). En `Dreamcast.sv` salen su
  línea del OSD, la instancia, sus cables y su escritura por el cargador (`ft_ack`), y `~ft_ready` de las razones para
  retener la máquina; sale de `files_dreamcast.qip`. El OSD usa índices fijos (`O[19]`), así que las demás opciones no
  se corren; `status[19]` queda libre. Se quedan `dc_rtc.sv` (la hora de MiSTer al reloj del AICA), la pantalla de
  fecha de la BIOS y `dc_flash_sd.sv` (la flash en `boot1.vhd`). El módulo, `sim/dc/run_flash_time.sh` y
  `tools/flash/dc_flash_time.py` siguen en el repositorio, fuera de la compilación; `dcsim --flash-time` sigue para
  el simulador.

Pruebas:

- El banco del renderizador (`sim/aw2d/run.sh`, `TB=23`), las diez corridas de escenas al azar de `regress.sh`
  (texturas al azar, con paso de fila en la mitad de las de orden de barrido, cachés que se pisan, cuarenta texturas VQ,
  memoria lenta y ocupada): 0 píxeles distintos del modelo en 12,9 millones, antes y después. Relojes en total
  129,59 millones antes y 129,66 después (+0,05 %; cada corrida varía entre −4 y +6 % por cómo caen las peticiones a la
  memoria).
- `sim/dc/lint.sh` bien (con el top `emu`, sin `dc_flash_time`); `run_rtc.sh` y `run_flash_sd.sh` (con la flash del
  dueño: montaje, guardado tras la pausa, al abrir el OSD, escrituras durante un guardado, solo lectura) pasan.
- La máquina completa, la v0.2 (obj_v2) y la v0.3 (obj_v3) lado a lado con lo mismo (`--bios`, la flash del dueño,
  `--rtc 2366841600 --flash-time`, el disco de Yukawa, el VMU vacío, 1000 campos, un PNG cada 10; corridas cmp2 y
  cmp3): de los 100 cuadros, 98 iguales al píxel, la licencia en color en el 750 incluida
  (`capturas/v03_frio_licencia_campo750.png`, fuera de git); los mismos 347 sectores, ninguna excepción, el VMU igual al
  byte. Los cuadros 960 y 970 (un fundido del juego) difieren en una línea de 32 píxeles: en esa línea el corte entre
  la imagen nueva y la anterior del fundido cae una baldosa antes (x=96 en lugar de 128; valores 2 y 4, 49 y 56, los
  dos niveles vecinos del fundido). Es el momento en que el renderizador escribe la imagen que se está mostrando, que
  se corre unos relojes con la etapa nueva (655.671.076 instrucciones en 1000 campos frente a 655.675.912), no un
  texel distinto.

**La semilla 3 de la v0.3 (1f2463c), compilada por el dueño el 2026-12-30** (informes en
`quartus-2026-12-30-v03-semilla3/`, fuera de git): cabe y casi cumple. **No se instala** hasta que una semilla cumpla.

| | v0.2 (semilla 3) | v0.3 (semilla 3) |
|---|---|---|
| ALM | 41.080 (98 %) | 40.205 (96 %) |
| LAB usados | 4.190 de 4.191 | 4.189 de 4.191 |
| M10K / DSP | 534 / 93 | 534 / 93 |
| Enrutado medio / pico | 57,2 % / 77,7 % | 56,5 % / 79,4 % |
| Holgura del sistema (81 MHz) | −1,683, TNS −40,288 | **−0,180**, TNS −0,526 |
| Holgura de la CPU (73,6 MHz) | −0,271, TNS −0,271 | **−0,062**, TNS −0,225 |

Hold de todos los relojes en positivo (sistema +0,248, CPU +0,331). El ajuste tardó 47 minutos.

Dónde bajaron los ALM frente a la v0.2: `holly_pvr` −360 (el núcleo del renderizador −383, el texturizador
2.022 → 1.929: la multiplicación ya entra en el bloque DSP con sus registros), la opción quitada `dc_flash_time` −111,
y la CPU −241, casi todo el divisor de la FPU (`u_fdiv` 825 → 588, sin cambiar su código: lo de la v0.2 era el
empaquetado con el chip lleno). El VMU queda igual (`holly_maple` 461, `dc_vmu_sd` 222). En total −875 ALM.

Lo que falta: −0,180 en el sistema y −0,062 en la CPU, de lo que dicen las rutas (`rutas.tcl`) y las semillas 1, 2 y 4,
pedidas al dueño el 2026-12-30.

**Las rutas de esa semilla** (`quartus-2026-12-30-v03-semilla3/`, los ocho informes): solo ocho destinos fallan.

- Sistema, −0,180: de `holly_ch2|fwp` (el puntero de escritura de la FIFO del canal 2) por la resta `fn = fwp − frp`
  (su cadena de acarreo), `fn != 0` (`ta_valid`, que en `aw_sys` es `c2_valid`), la elección entre el canal 2 y la
  escritura de la CPU en `holly_pvr` (`sel_c2`, 35 destinos), `ti_data` y la cuenta de largos de los parámetros hasta
  `ei_64`; 61 % del retardo es cableado.
- Sistema, −0,175 y −0,007: de `aw2d_tex|last_line` y `f_a` (el píxel de la cola y la última línea pedida) por la
  prueba de si la línea está (`f_have`), las líneas por pedir (`f_m`), la elección de la primera (`f_line`) y el dato
  que se escribe en las etiquetas (`tw_data`) hasta la memoria `g_ftag`; 70 % cableado.
- La multiplicación de la v0.3 (`sv0`/`sv1`) ya cumple: +0,192 en el peor caso listado.
- CPU, −0,062: de `int_pipe|fwd_lane_b` (el reenvío de operandos, 60 destinos) por el valor reenviado, el error de
  dirección (`address_error`), la detención de la carga de IF/ID (`ifid_ld_r`, `ifid_ld_dat`, 168 destinos) hasta
  `ifid.inst`; 10 niveles, 63 % cableado. Es otra ruta que la de `r_t` de la v0.2 y la misma familia que el gemelo del
  error de dirección de 2026-12-24.

**Las semillas 1 y 2 de la v0.3** (1f2463c, `semillas.bat` del dueño el 2026-12-30; `semillas.txt` con las semillas 3, 1
y 2 en `quartus-2026-12-30-v03-semillas/semillas_3_1_2.txt`, fuera de git). La 4 seguía compilando.

| Semilla | Sistema (81 MHz) | CPU (73,6 MHz) |
|---|---|---|
| 3 | −0,180 (TNS −0,526) | −0,062 (TNS −0,225) |
| 1 | −0,493 (TNS −1,822) | +0,073 |
| 2 | +0,039 | −0,067 (TNS −0,498) |
| 4 | −0,483 (TNS −1,322) | +0,149 |

Hold, recovery, removal y ancho de pulso en positivo en las cuatro (la semilla 4 llegó después, en
`quartus-2026-12-30-v03-semillas/semillas.txt`). Ninguna cumple los dos relojes a la vez: cada reloj cumple en alguna
semilla, así que lo que falta es de colocación. Al dueño se le dieron pasos para probar en la placa la semilla 2, solo
como prueba (la CPU 0,067 ns por debajo de lo exigido, a 73,6 MHz), con `entregas/v0.3/boot2.zip` (el `boot2.vhd`
vacío de siempre, la misma SHA-256), y se le pidieron las rutas del sistema de la semilla 4, para ver si los dos
arreglos de `claude/v0.3-tiempos` las cubren antes de compilarla.

## Rama `claude/v0.3-tiempos`: dos arreglos exactos para las rutas de la v0.3 (2026-12-30)

Desde `claude/v0.3` (d5bbfb0), para usar solo si ninguna de las semillas 1, 2 y 4 de la v0.3 cumple. Las dos son
cambios de lógica equivalentes, no quitan nada ni cambian un reloj de lo que hace la máquina:

- `rtl/holly_ch2.sv`: `f_any = fwp != frp` en lugar de `fn != 0` (en `ta_valid`, `ypop`, `pop_yuv` y la espera del
  final). Con punteros de 6 bits, `fwp − frp` es 0 si y solo si son iguales, así que es lo mismo sin la resta: la
  comparación de 6 bits cabe en una LUT en lugar de la cadena de acarreo (unos 1,1 ns de celdas en la ruta) y una LUT.
  Ahorro estimado en la ruta de −0,180: unos 0,6 ns.
- `rtl/aw2d_tex.sv`: `f_line` elige por `f_m` en lugar de `f_first`. `f_first` es el bit más bajo de `f_m`, así que la
  primera línea elegida es la misma (y con `f_m` en 0 las dos dan `f_a[3]`, que nadie usa entonces); quita la suma de
  `f_first` del camino a las etiquetas. Ahorro incierto: Quartus puede haberla quitado ya (la ruta pasa de `f_m[0]` a
  la elección directo); la ruta es sobre todo cableado.
- La CPU (−0,062) no se toca: la ruta es lógica del autor de la CPU (el reenvío, el error de dirección y la detención
  de IF/ID). Acortarla exige rehacer cómo se detiene la carga de IF/ID cuando la instrucción en EX puede dar error de
  dirección, con riesgo en todas las instrucciones; lo que la arreglaría sin riesgo es otra semilla. En la v0.1 la
  semilla 3 cumplió en la CPU con +0,051.

Pruebas:

- El banco del renderizador, las diez corridas de `regress.sh`: 0 píxeles distintos y los mismos relojes, corrida por
  corrida, que la v0.3.
- `sim/holly/run_ch2.sh` (el canal 2 detrás del árbitro de la DDR3): 317 de 317 comprobaciones, el mismo reloj de cada
  transferencia que sin el cambio. (Con `NAOMI=1`, la variante con el conversor YUV de NAOMI, falla igual con y sin el
  cambio: 302 de 382, los mismos números; es de esa variante, que la Dreamcast no compila.)
- La máquina completa contra la v0.3, con lo mismo que la corrida cmp3 (corrida cmp4, obj_v3t): los 100 cuadros iguales
  al píxel, las mismas 655.671.076 instrucciones y el mismo PC final en 1000 campos, los mismos 347 sectores, ninguna
  excepción, el VMU igual al byte. Es la misma máquina reloj por reloj.

**HITO, 2026-12-30: la semilla 2 de la v0.3 en la placa**, solo como prueba (no cumple los tiempos: la CPU −0,067):
según el dueño, el VMU funciona y "Juego" desde el menú de la BIOS entra al juego sin Reset; a 73,6 MHz lento, a 90 MHz
algo más rápido y fluido. Detalle en `docs/compatibilidad.md`. Falta saber con qué juego y si el guardado sobrevive a
un apagado. Después (mismo día): Crazy Taxi guardó en el VMU (23 bloques) y la partida siguió tras Reset, salir al
menú y volver a cargar el core, o sea que el guardado en `boot2.vhd` de la SD funciona; falta un apagado completo.

**Las rutas del sistema de la semilla 4** (`quartus-2026-12-30-v03-semillas/semilla4_rutas/`): otra ruta que las de la
semilla 3, que los dos arreglos de arriba no cubren. −0,483: de `aw2d_tex|rq_wp[0]` (la cola de peticiones de líneas
del texturizador, `tx_req`) por la elección del árbitro de la DDR3 (`aw2d_ddrarb` `rsel`, `sel`, 83 destinos) a
`m_busy[10]`, el reparto del puerto de Maple con el guardado del VMU (`m_busy[10] || vsd_own` en `aw_sys.sv`, que
Quartus puso como `u_vsd|always2`), el estado de Maple y su petición (`a_rd[10]`, un registro que Quartus movió); 10
niveles, 71 % cableado. Del mismo origen, −0,253 a `rsel` y −0,060 y −0,048 a `Add11`. Las más justas que siguen
(`holly_pvr|tst`, `fs`, `emu|hold`, `lm_req`, entre −0,207 y +0,11) terminan todas en la misma petición de Maple: es la
vuelta árbitro → ocupado → Maple → petición, y el reparto del VMU la alargó.

**El tercer arreglo** (en esta misma rama), exacto:

- `rtl/aw_sys.sv`: a `holly_maple` le llegan `m_busy[10]` y `m_rvalid[10]` sin la puerta de `vsd_own`, y las peticiones
  del puerto son `vsd_rd | mp_rd` y `vsd_we | mp_we` en lugar de elegir por `vsd_own`; `vsd_busy` es `m_busy[10]`. Es lo
  mismo: `vsd_own` sube solo con Maple en `S_IDLE` y lo deja ahí (`pause`), donde no pide ni mira el ocupado ni las
  respuestas; baja solo cuando la última lectura de `dc_vmu_sd` ya volvió (`m_req` sigue arriba durante `S_SV_RW`);
  `dc_vmu_sd` pide solo con `own` y Maple no pide en `S_IDLE`. Quita del camino de −0,483 la puerta y el mux.
- La dirección del VMU en la DDR3, `CART_BASE | vsd_word` en lugar de `+`: los 19 bits bajos de `CART_BASE` son 0, así
  que da lo mismo sin sumador.
- Si con esto la semilla siguiente aún fallara ahí, lo que queda es registrar la petición de Maple (un reloj más por
  acceso de Maple a la DDR3, que no se nota: Maple hace unos cientos de accesos por campo). No está aplicado, porque
  cambia un reloj: lo decide el dueño.

**El simulador con el VMU en la SD** (`sim/dc/tb_dc_top.sv`, desde 2026-12-30): hasta ahora la máquina completa del
simulador no tenía `dc_vmu_sd` (el VMU se cargaba directo en la DDR3 con `--vmu-file`), así que el reparto del puerto
de Maple no se probaba entero. Ahora `tb_dc_top` tiene `dc_vmu_sd` como `Dreamcast.sv`, sobre el puerto prestado de
`aw_sys`, y el lado de hps_io y Main_MiSTer de la imagen 2 (como el de `tb_vmu_sd.sv`): con `+vmusd=archivo` (el
`boot2.vhd` en hexadecimal, un byte por línea) monta la imagen al empezar y cada sector que el core guarda va a
`archivo.out`, la imagen entera. El guardado salta 2^24 relojes (0,2 s) después de la última escritura en lugar de 2^28
(`IDLE_W` 24), para que una corrida lo vea. `sim/dc/build.sh` compila `dc_vmu_sd.sv`.

**Las pruebas del tercer arreglo en el simulador (2026-12-30)**, con `tools/vmu_prueba.py` (un VMU formateado con un
archivo de datos de 2 bloques, `DCSIM_PRUEBA`):

| Prueba | v0.3 (d5bbfb0 con el banco nuevo) | `claude/v0.3-tiempos` (c3ad04b) |
|---|---|---|
| Arranque con el disco de prueba, 1000 campos, el VMU montado de la SD | 655.671.076 instrucciones, 1.351.236.768 relojes del sistema, PC final 8C05E650, 347 sectores leídos | lo mismo; los 100 cuadros iguales a los de la v0.3 |
| La BIOS sin disco: File, la tarjeta A-1, el archivo, Delete, Yes (guion de Maple sobre estados guardados en los campos 940, 1045, 1125 y 1145) | no corrida (el resultado se comprueba solo, abajo) | la BIOS ve "198 Free" y el archivo con su nombre, su texto y su fecha; al borrar, Maple escribe los bloques 253 y 254 y el core guarda 8 sectores (248 a 255) en la imagen |

La imagen guardada se comparó byte a byte con la de entrada: solo cambian 23 bytes, en los bloques 253 y 254: la
entrada del directorio de `DCSIM_PRUEBA` queda en ceros y sus dos bloques de la FAT (198 y 199) pasan a libres
(FFFC), así que la FAT dice 200 libres. Es justo lo que tiene que hacer un borrado, así que el camino entero del
guardado (Maple escribe en la DDR3, `dc_vmu_sd` toma el puerto prestado, lee la DDR3 y escribe la SD) funciona con el
tercer arreglo. Los guiones están en el registro del hilo; los estados quedan fuera de git.

**Las semillas de `claude/v0.3-tiempos` (fbb0682), compiladas por el dueño (2026-12-30 y 31; el archivo está en la
carpeta `quartus-2026-12-30-v03-tiempos/semillas.txt` de la carpeta del proyecto, fuera de git): la semilla 5 cumple
todos los tiempos.**

| Semilla | Sistema (81 MHz) | CPU (73,6 MHz) |
|---|---|---|
| 1 | −0,069 ns (TNS −0,105) | +0,256 ns |
| 2 | −0,041 ns (TNS −0,121) | −0,507 ns (TNS −8,284) |
| 3 | +0,061 ns | −0,079 ns (TNS −0,178) |
| 4 | +0,126 ns | −0,209 ns (TNS −1,074) |
| **5** | **+0,086 ns** | **+0,253 ns** |
| 6 | −0,280 ns (TNS −1,048) | −0,195 ns (TNS −0,318) |
| 7 | −0,101 ns (TNS −0,649) | −0,062 ns (TNS −0,213) |
| 8 | −0,019 ns (TNS −0,019) | −0,082 ns (TNS −0,159) |
| 1 (de nuevo, al final de la tanda) | −0,069 ns | +0,256 ns (lo mismo que la primera vez) |

En la semilla 5 ninguna holgura es negativa: setup como arriba; hold, la más justa +0,241 ns (sistema); recovery +3,295
y removal +1,576 (CPU); ancho de pulso, la más justa +0,617. Es la primera compilación desde la v0.1 que cumple con el
VMU, "Juego" desde el menú y la hora sin la opción "MiSTer time to flash". Se instala en lugar de la semilla 2 de la
v0.3 que el dueño tiene de prueba (`docs/probar-v0.3.md`). Los arreglos sí movieron el sistema: en la v0.3 las
semillas lo fallaban hasta por −0,493; aquí lo cumplen tres de las ocho semillas y el peor es −0,280.

**La semilla 5 en la placa (2026-12-31):** el dueño la instaló (la suma del `.rbf` en su carpeta, 97013c27..., es la
del archivo que subió) y dijo, mientras la probaba: "va funcionando muy bien". Con ella se arma el release v0.3
(`docs/release-v0.3.md`).

## La raíz cuadrada de dos bits por reloj (2026-12-31, rama `claude/fsqrt`)

**Por qué:** en la demostración de Crazy Taxi, medida en el simulador (rama `claude/medir`, `docs/medir.md`), la CPU
frena el juego y la mitad de su tiempo va a una función de distancia con `fipr` y `fsqrt`; solo la espera de la raíz
era el 21 % de los relojes. El dueño lo pidió el 2026-12-31 ("Sí, empiézala").

**El cambio** (`rtl/sh4_fpu.sv`, `S_SQRT`, solo en la unidad de la división, `DIVU`): la raíz restauradora hacía un bit
por reloj (27 relojes de cuenta); ahora hace dos pasos seguidos por reloj, como ya hacía la división, y el bit 27 solo
en el último: 14 relojes de cuenta. Cada paso es el de antes, con el mismo resto y la misma raíz tras cada bit, así que
el resultado no cambia. Relojes desde `go` hasta `done`: `fsqrt` de 30 a 17; `fsrra` (raíz y luego división) de 47 a
34. `int_pipe.sv` espera el `done` de la unidad, así que no hay nada más que cambiar.

**Prueba de igualdad** (`sim/sh4/run_fsqrt.sh`, `sim/sh4/tb_fsqrt.cpp`, unos 2 minutos): la unidad nueva contra la de
antes (90e52a6) y contra `sqrtf` del PC en el modo de los juegos (ceros en vez de subnormales, redondeo al par; `fsrra`
contra el `1.f / sqrtf(x)` de Flycast). Todas las mantisas de un exponente par y de uno impar (la raíz depende solo de
la mantisa y de la paridad del exponente), todos los exponentes con 4096 mantisas y los dos signos, y los casos
especiales (ceros, infinitos, NaN, subnormales, negativos): 18.874.385 `fsqrt` y 4.194.321 `fsrra`, ninguno distinto
ni de la unidad de antes ni de la referencia. Desde `start`, 19 relojes (antes 32) y 35 (antes 48). `sim/dc/lint.sh`
OK.

**Espacio y profundidad** (Yosys, LUT de 6, la unidad con `DIVU`): de 829 a 857 LUT (+28; Yosys cuenta de más frente
a Quartus, quizá 20 a 30 ALM), sin registros nuevos. El registro más profundo pasa a ser el de la raíz, 22 niveles
(antes 14); el paso doble de la división, que ya está en la placa y cierra, mide 20 aislado de la misma forma
(`divstep` 20, un paso de raíz 12, dos 22). Los dos van en el reloj de la CPU con dos restas encadenadas de 26 a 29
bits, que en Quartus usan cadenas de acarreo; el riesgo para los tiempos es pequeño, pero solo la compilación lo dice
(la semilla 5 de la v0.3 cerró por +0,253 ns en la CPU).

**Lo que gana, medido en el simulador** (versión para medir con este cambio, desde los mismos estados guardados que
antes, campo 2300; las primeras 18.792 instrucciones salen iguales y en el mismo orden, la nueva va adelantada en
relojes). El simulador con el cambio no aceptaba esos estados porque Verilator los marca con una firma del modelo; como
las únicas variables distintas son las provisionales del paso de la raíz (sin valor entre relojes), se le puso la lectura
del estado del modelo de antes, con `rr` y `tt` leídas en `rr1` y `tt1`. Ese arreglo es solo de la carpeta de
compilación, no del repo):

| | Antes | Con la raíz nueva |
|---|---|---|
| Crazy Taxi, demostración, campos 2300 a 2310: instrucciones en los mismos 13,2 millones de relojes | 5.558.076 (IPC 0,421) | 6.346.506 (IPC 0,480, +14 %) |
| Crazy Taxi, ventanas de 60 campos (2340 a 2520): imágenes por segundo | 18, 20 y 15 (53 en 3 s) | 19, 20 y 17 (56 en 3 s, +6 %) |
| Crazy Taxi, cuatro ventanas de la CPU (2314 a 2488): IPC e instrucciones | 57, 53, 55, 52 (114.362.408) | 57, 55, 57, 55 (118.119.219, +3,3 %) |
| Power Stone, primera pelea, campos 2300 a 2310: instrucciones en los mismos relojes | 7.596.636 | 7.607.910 (+0,15 %) |
| Power Stone, imágenes por segundo (2340 a 2400) | 30 | 29 a 30 |

Es decir: donde la demostración busca el punto más cercano la CPU rinde un 14 % más; en el resto, de 0 a 6 %; en 3 s
de demostración, un 6 % más de imágenes (de 17,7 a 18,7 por segundo) y nada en Power Stone. Menos de lo estimado (cerca
del 10 % en toda la demostración): la raíz solo pesa en algunas escenas, y el `fipr` y las cargas de la FPU que van
antes siguen esperando igual.

**Decisión del dueño (2026-12-31):** "Juntarla con la próxima": la rama queda lista y sin compilar hasta que haya otra
mejora de la CPU para compilar las dos juntas. Sobre el espacio: la v0.3 (semilla 5) usa 40.205 ALM (96 %) pero 4.189
de 4.191 LAB, así que hasta 20 a 30 ALM más pueden pedir que el Fitter apriete; solo la compilación lo dice.

## Las sumas y restas de la FPU en 3 relojes (2026-12-31, rama `claude/fsqrt`, encima de la raíz)

**No están en esta rama (`claude/fsqrt-raiz`):** compiladas con la raíz, su alineación en el primer reloj no cumplió
los tiempos y el dueño eligió dejar solo la raíz (abajo, "La raíz y las sumas compiladas"). El cambio, sus pruebas y
sus medidas siguen en la rama `claude/fsqrt` (8cc8722).

**Por qué:** de la lista de abajo, el dueño eligió "Sumas más cortas" (2026-12-31), la que menos ocupa, para compilarla
junto con la raíz de dos bits por reloj.

**El cambio** (`rtl/sh4_fpu.sv`, unidad principal): `FADD` y `FSUB` alineaban el número menor en `S_ALIGN`, un reloj
propio; ahora lo alinean en el primer reloj, a la vez que comparan cuál es mayor, con el mismo desplazamiento y el
mismo bit pegajoso, y pasan directo a `S_ADD`. De `go` a `done`: 3 relojes en vez de 4 (desde `start`, 4 en vez de
5). `FMAC` sigue alineando en `S_ALIGN`, después de su producto, y no cambia. `int_pipe.sv` espera el `done` de la
unidad, no cuenta relojes, así que recibe el resultado un reloj antes sin cambiar nada (lo confirma el simulador del
sistema: abajo).

**Prueba de igualdad** (`sim/sh4/run_fadd.sh`, `sim/sh4/tb_fadd.cpp`): la unidad nueva contra la de 692db73 (la suma en
4 relojes) en `FADD`, `FSUB`, `FMUL`, `FMAC`, `FLOAT`, `FTRC`, `FCMP/EQ` y `FCMP/GT`, empezadas por `start` y por
`go`, al par y hacia cero, y `FADD` y `FSUB` también contra la suma SSE del PC en el mismo modo (ceros en vez de
subnormales). Operandos cercanos entre sí, con todas las diferencias de exponente, opuestos casi iguales (la
cancelación), muy chicos, muy grandes y especiales: 20 millones de sumas y 20 de restas por modo y 5 millones de cada
una de las otras, ninguna distinta de antes ni de la referencia. `sim/dc/lint.sh` OK; `run_fsqrt.sh` sigue sin
diferencias.

**Espacio y profundidad** (Yosys, LUT de 6, la unidad principal con `sh4_fvec`): de 9.910 a 9.997 LUT (+87; en Quartus
quizá 40 a 60 ALM), sin registros nuevos. El registro del número alineado (`ya`) pasa de 18 a 19 niveles; en el mismo
reloj el producto (`rm`) mide 22 sin los DSP que Quartus usa para él. La ruta más larga de la unidad no cambia (la de
`sh4_fvec`). Un solo alineador para la suma y `FMAC` salió más grande en Yosys (10.015) y se dejó en dos.

**Lo que gana, medido en el simulador** (versión para medir con las dos mejoras, desde los mismos estados del campo
2300; las instrucciones salen iguales y en el mismo orden hasta la primera interrupción):

| | Antes | Con la raíz | Con la raíz y las sumas |
|---|---|---|---|
| Crazy Taxi, campos 2300 a 2310: instrucciones en 13,2 millones de relojes | 5.558.076 | 6.346.506 (+14,2 %) | 6.529.515 (+17,5 %) |
| Crazy Taxi, cuatro ventanas de la CPU (2314 a 2488): instrucciones | 114.362.408 | 118.119.219 (+3,3 %) | 118.857.855 (+3,9 %) |
| Crazy Taxi, imágenes en 3 s (2340 a 2520) | 53 (18, 20, 15) | 56 (19, 20, 17) | 56 (19, 20, 17) |
| Power Stone, campos 2300 a 2310: instrucciones | 7.596.636 | 7.607.910 (+0,15 %) | 7.664.107 (+0,9 %) |
| Power Stone, imágenes por segundo (2340 a 2400) | 30 | 29 a 30 | 30 |

Las sumas añaden un 3 % de trabajo en la escena de las distancias de Crazy Taxi y menos del 1 % en el resto y en Power
Stone: lo calculado (2,5 y 1 %). En 3 s de demostración no sale una imagen más que con la raíz sola. Las dos juntas,
sin compilar: en Yosys unas 115 LUT más que la v0.3, con 4.189 de 4.191 LAB usados en su semilla 5.

## La raíz y las sumas compiladas: no cumplen; queda solo la raíz (2026-12-31)

**La compilación** (el dueño, `C:\dc-fsqrt`, rama `claude/fsqrt`, semilla 5; informes en la carpeta del proyecto,
`quartus-2026-12-31-fsqrt/`, con las rutas de `tools\timing\rutas.tcl`): coloca, pero no cumple. CPU −0,582 ns (TNS
−1,856), sistema −0,286 (TNS −0,880); los otros relojes y el hold cumplen. 41.113 de 41.910 ALM (98 %), 38.757
registros, 534 de 553 bloques de RAM, 93 de 112 DSP.

**Las rutas que fallan:**
- CPU, 7 registros de destino. Cinco son de las sumas cortas: de `u_fpu|res[9]` a `u_fpu|ya[25]`, `ya[28]`, `ya[33]`,
  `ya[0]` y `ya[12]`, de −0,291 a −0,071 ns (el resultado anterior por el desvío de `a_x`/`b_x`, la comparación de
  magnitudes y el desplazamiento: la alineación que las sumas pusieron en el primer reloj). Suman −0,923 del TNS. Los
  otros dos son lógica anterior: `fwd_lane_a[0]` a `r_t_agu` (−0,582) y a `r_t` (−0,351), con tramos de cableado de
  hasta 1,9 ns: colocación.
- Sistema, 7 registros, todos lógica anterior: `aw2d_core` `wx` a `cur[0][21..26]` y `cur[5][26]` (la peor −0,286) y
  `aw2d_lb` `pk[2]` a `lui_r[4]` (−0,040), con registros duplicados por el Fitter (`~DUPLICATE`).
- La raíz (`S_SQRT`, `u_fdiv`) no sale en ninguna ruta negativa.

**El espacio:** Yosys daba unas 115 LUT más que la v0.3 y el ajuste subió unos 900 ALM (de 40.205 en la semilla 3 de
la v0.3 a 41.113). La diferencia es casi toda del Fitter, no de la lógica: con tiempos negativos reparte la lógica en
más ALM a medio llenar y duplica registros para acortar caminos (los `~DUPLICATE` de las rutas), y ya antes la cuenta se
movió unos 900 ALM con cambios pequeños de lógica (41.080 en la v0.2, 40.205 en la v0.3). El resumen no separa las dos cosas; el informe completo del Fitter (`Dreamcast.fit.rpt`, la tabla de uso
de recursos) sí.

**Decisión del dueño (2026-12-31):** "Solo la raíz". Motivo: las sumas son la causa de 5 de los 7 registros de la CPU
que fallan y dan menos del 1 % de más; la raíz no aparece en las rutas y es la que da el 6 % en Crazy Taxi. Para eso,
la rama `claude/fsqrt-raiz` (desde `claude/fsqrt`): `rtl/sh4_fpu.sv` es el de 692db73 (la raíz de dos bits por
reloj sobre la v0.3, sin las sumas); el resto del RTL es el de la v0.3. Comprobada: `sim/sh4/run_fsqrt.sh` (18.874.385
`fsqrt` y 4.194.321 `fsrra`, ninguno distinto de la unidad de antes ni de `sqrtf`), `sim/dc/lint.sh` OK, y el sistema
completo en el simulador con este mismo RTL (Crazy Taxi y Power Stone desde sus estados guardados, arriba). Las pruebas
de sh4zam (`claude/sh4zam`) no se repitieron aquí, porque esta máquina no tiene la cadena `sh-elf` con
`-m4-single-only`; las dos unidades de la FPU de esta rama ya pasaron por ellas: la principal es la de la v0.3, la de
la división la de `claude/fsqrt`, y las dos pasaron sin errores.

**Para compilarla** (una semilla primero; la 5, la que cerró la v0.3, porque fuera de la división el diseño es el de la
v0.3, unas 28 LUT más, y es la que más probabilidad tiene de colocarse parecido):

1. `git clone -b claude/fsqrt-raiz https://github.com/K470r/DreamCast-MiSTer C:\dc-raiz`
2. `cd /d C:\dc-raiz`
3. `tools\timing\semillas.bat "C:\intelFPGA_lite\17.0\quartus\bin64" 5`

Subir `output_files\semillas.txt` y `output_files\semilla_5\Dreamcast.fit.summary`. No instalarla antes de revisar
los tiempos. Si no cumple, las rutas (`tools\timing\rutas.tcl`) dicen si es la raíz o la colocación; la salida sería
otra semilla.

**La compilación (2026-12-31, el dueño, `C:\dc-raiz`, rama `claude/fsqrt-raiz` en 6cdde9a, semilla 5): cumple todos
los tiempos.** Setup: sistema +0,077 ns, CPU +0,247; los demás relojes en positivo y TNS 0. Hold: el peor +0,128
(sistema), CPU +0,296. Ajuste: 40.392 de 41.910 ALM (96 %), 38.730 registros, 534 de 553 bloques de RAM, 93 de 112
DSP, unos 190 ALM más que la semilla 3 de la v0.3 (40.205). Informes en la carpeta del proyecto,
`quartus-2026-12-31-raiz/` (`semillas.txt`, `Dreamcast.fit.summary`). Se instala como `Dreamcast_raiz_20261231.rbf`
junto a la v0.3, para probarla en la placa (Crazy Taxi a 73,6 MHz: imagen, guardado y fluidez). Falta esa prueba;
después, unirla a `main` y el lanzamiento, si el dueño lo pide.

Para instalarla (la SD en la unidad `F:`):

```
copy /y C:\dc-raiz\output_files\semilla_5\Dreamcast.rbf F:\_Console\Dreamcast_raiz_20261231.rbf
```

**En la placa (2026-12-31, el dueño, Crazy Taxi a 73,6 MHz):** "Se nota un poquitín mas de fluidez que en la 0.3";
la música de la intro "va un poco mejor"; la partida guardada en el VMU "sigue ahí luego de reiniciar"; y "Los fallos
gráficos son los mismos entre las dos (algunos coches se hacen como invisibles)". Detalle en `docs/compatibilidad.md`.
Después precisó que fue en la partida, al acercarse demasiado a otro taxi, que se vio medio transparente, y que puede ser
un efecto del juego; pidió no perseguirlo hasta mandar una foto o video. Lo descartado hasta entonces, en
`docs/compatibilidad.md`.
Queda por decidir si sale como v0.4.

**Sale como v0.4 (2027-01-01).** El dueño: "Sí, prepara la v0.4". Es esta compilación (6cdde9a, semilla 5), con el
nombre `Dreamcast_20270101.rbf` (la v0.3 ya usa el 20261231). El release, sus archivos, la instalación y cómo
publicarlo: `docs/release-v0.4.md`; el README pasa a la v0.4. El `rtl/` no cambia frente a lo compilado; los commits
que siguen a 6cdde9a en la rama son solo documentación. El paquete se arma en la carpeta del proyecto
(`entregas/release-v0.4/` y su zip), fuera de git.
El `.rbf` que subió el dueño (`C:\dc-raiz\output_files\semilla_5\Dreamcast.rbf`, 4.622.196 bytes): SHA-256
4dad13b45bc98be72e163765791e57b25465965dc5068415676acd75d3944158, comprobada tras copiarlo al paquete.

**Publicada (2027-01-01, el dueño, en GitHub).** El PR #5 unido a `main` con un commit de unión; el tag `v0.4` es
`main` en faa7611. Revisado desde aquí: título "v0.4 (versión de prueba)", marcada como pre-release (como la v0.1 y la
v0.3, así que ninguna sale como "Latest"); las notas son las de `notas-release-v0.4.md`, en español e inglés, y el
enlace a `docs/release-v0.4.md` existe en el tag; cuatro archivos, ninguno de más: `Dreamcast_20270101.rbf`
(4dad13b4…), `MiSTer` (d9c60e91…), `boot2.vhd` (9e156552…) y `SHA256SUMS.txt` (165f839c…), con las sumas que da
GitHub iguales a las del paquete.

## Cuánto pesan FSCA y FSRRA en los juegos (2026-12-31)

**Por qué:** las pruebas de sh4zam (rama `claude/sh4zam`, `docs/sh4zam.md`) vieron que FSCA (seno y coseno) y FSRRA
(raíz inversa) son las cuentas más lentas de la FPU (40 y 36 relojes con la raíz nueva) y que no salen idénticas al
chip; calcularlas con las multiplicadoras de `sh4_fvec` las dejaría iguales al chip en unos 20 y 17 relojes (estimado,
sin construir). El dueño pidió medir antes cuánto pesan ("Mide cuánto pesan", 2026-12-31).

**Cómo:** registros de la CPU de 10 u 11 campos del simulador con la raíz y las sumas nuevas (`claude/fsqrt`), desde
los estados guardados, en cinco escenas, y `tools/perfil/pesa.py`, que cuenta cada instrucción, su propia espera y la de
la instrucción que lee su resultado (con `tools/perfil/causa.py`). En Power Stone sin su bucle de espera de la imagen.

| Escena (campos) | FSCA: veces | FSRRA: veces | FSCA: % de los relojes | FSRRA: % de los relojes |
|---|---|---|---|---|
| Crazy Taxi, demostración (2300 a 2310) | 2.018 | 318 | 0,52 | 0,15 |
| Crazy Taxi, demostración (2440 a 2449) | 5.738 | 890 | 1,67 | 0,44 |
| Crazy Taxi, carrera, el taxi quieto (2901 a 2911) | 3.510 | 900 | 0,95 | 0,43 |
| Power Stone, primera pelea (2300 a 2310) | 5.736 | 0 | 1,86 | 0 |
| Power Stone, primera pelea (2380 a 2389) | 6.432 | 0 | 2,26 | 0 |

Por imagen: FSCA de unas 550 a 1.700 veces en Crazy Taxi y de 1.000 a 1.300 en Power Stone; FSRRA de 90 a 270 en Crazy
Taxi y ninguna en Power Stone. Cada FSCA espera unos 35 relojes entre ella y quien usa su resultado.

**Lo que se ganaría con 20 y 17 relojes** (un techo: los 20 relojes de menos por FSCA y 19 por FSRRA, todos
ahorrados): en Crazy Taxi del 0,35 % al 1,1 % del tiempo de la CPU según la escena; en Power Stone del 1,1 % al
1,3 %. En Power Stone no sube las imágenes por sí solo (la CPU y el dibujo siguen sin caber en un campo); en Crazy
Taxi, menos que las sumas cortas.

**El espacio, estimado:** libera `fsca_unit.sv` (162 ALM, su tabla de 1.024 entradas y la interpolación). Costaría la
tabla de coeficientes (51 palabras, unos 20 a 50 ALM como lógica, o un bloque de RAM), el control de los 3 o 4 pasos y
los selectores que llevan sus operandos a las entradas de `sh4_fvec`, de 128 bits cada una (unos 100 a 200 ALM). El
saldo va de unos 40 ALM libres a unos 90 de más: no está claro que libere sitio. Además pondría lógica nueva en las
entradas de `sh4_fvec`, cuyas etapas ya están juntas hasta donde da el reloj.

**Recomendación:** no hacerlo ahora por velocidad, porque pesa poco. Lo que sí daría es exactitud: FSCA y FSRRA iguales
al chip. Queda como mejora de fidelidad para más adelante, si un juego muestra la diferencia.

## La próxima mejora de la CPU: dónde espera todavía (2026-12-31)

Con los registros de 11 campos del simulador (Crazy Taxi en su demostración con la raíz nueva, campos 2300 a 2310;
Power Stone en la primera pelea, sin su bucle de espera de la imagen) y `tools/perfil/causa.py`, que reparte la espera
de cada instrucción según quién la hace esperar: el resultado de una operación de la FPU que ella lee (dato), la FPU
todavía ocupada con la anterior (unidad) u otra cosa; `tools/perfil/cargas.py` reparte las de memoria por tamaño.

| Espera, en % de todos los relojes | Crazy Taxi | Power Stone |
|---|---|---|
| el resultado de `fsqrt` (ya con la raíz nueva) | 14,0 | 0 |
| el resultado de `fipr` y `ftrv` | 9,6 | 4,8 (y 1,9 de `ftrv` tras otro `ftrv`) |
| sumas, restas, productos y `fmac`: su resultado | 6,4 | 4,0 |
| sumas y restas: la FPU ocupada con la anterior | 4,4 | 1,0 |
| `fdiv`: su resultado y la división ocupada | 0,5 | 4,5 |
| memoria: cargas | 4,4 | 8,7 (4,0 de esperas de 30 relojes o más: lecturas a la DDR3) |
| memoria: guardados | 0,8 | 4,0 |
| `pref` a la cola de guardado | 0,4 | 4,7 (3,5 de esperas de 30 relojes o más) |

Lo que podría dar cada mejora, calculado sobre esos registros (un techo, sin construirla ni simularla), y lo que
costaría:

| Mejora | Crazy Taxi | Power Stone | Espacio, estimado | Riesgo para los tiempos |
|---|---|---|---|---|
| Sumas, restas y productos de la FPU encadenados (una nueva cada reloj, resultado en 3) | ~6 % | ~2 % | 200 a 400 ALM | medio-alto: la FPU y el control de resultados en `int_pipe` |
| La cola de guardado con dos líneas en camino (un `pref` no espera al anterior) | ~0,3 % | ~3 % | 150 a 250 ALM | medio |
| `fipr` y `ftrv` más cortos (de 9 a 6 y de 12 a 9 relojes) | ~3 % | ~2 % | poco | alto: sus etapas ya se juntaron hasta donde da el reloj |
| Sumas y restas en 3 relojes, sin encadenar | ~2,5 % | ~1 % | poco | medio: alinear y sumar en un reloj |
| La división de 4 bits por reloj (de 17 a 10) (hecha de otra forma: la sección siguiente) | ~0,3 % | ~2 % | ~100 LUT | alto: el doble de profundo |
| La raíz de 4 bits por reloj (de 17 a 10) (hecha de otra forma: la sección siguiente) | ~6 % | 0 | ~100 LUT | alto: el doble de profundo |

Ninguna da mucho por sí sola en los dos juegos. La que más da en los dos es la FPU encadenada, pero no cabe sin quitar
algo (lo elige el dueño; `docs/recortes.md`). Para comparar: subir la CPU a 90 MHz en el OSD da hasta un 22 % donde la
CPU limita, sin espacio, pero ese reloj no está comprobado en los tiempos. Propuesta para el dueño; nada empezado.



## La CPU contra sh4zam y contra el chip (2026-12-31, rama `claude/sh4zam`)

Las pruebas de la biblioteca sh4zam corren en el simulador sin errores de la CPU, con la v0.3 y con `claude/fsqrt`.
FIPR y FTRV salen iguales al chip; FSCA y FSRRA, muy cercanas pero no iguales, y son las más lentas de la FPU (40 y 36
relojes). Detalle, relojes de cada instrucción, puntos a mejorar y qué pruebas se conservan: `docs/sh4zam.md`.

## La división y la raíz con tabla y multiplicadores (2027-01-01, rama `claude/fdiv-dsp`, sin compilar)

**Por qué:** el dueño preguntó "¿como ganamos velocidad? ¿que nos inventamos?" y a la propuesta de hacer la división y la
raíz con los multiplicadores (DSP) que sobran contestó "Sí, arranca" (2027-01-01). En la tabla de arriba las versiones de
4 bits por reloj tenían riesgo alto por su profundidad; esta no repite pasos, así que no encadena restas.

**El cambio** (`rtl/sh4/sh4_fdiv.sv`, con su tabla en `sh4_fdiv_tab.sv`; reemplaza en `int_pipe.sv` a la unidad `DIVU` de
`sh4_fpu.sv`): una tabla de 512 entradas da una parábola para 1/a o para la raíz; dos multiplicadores la evalúan, otro
hace el cociente, y otro multiplica el resultado de vuelta para saber de qué lado quedó y redondear exacto. El detalle y la
razón de que sea exacto están en la cabecera del archivo y en `docs/sh4.md` ("The divider from a table and multipliers").

| Operación | Relojes antes | Relojes ahora |
|---|---|---|
| `fdiv` | 17 | 6 |
| `fsqrt` | 18 | 5 |
| `fsrra` | 34 | 11 |

(De `go` a `done`, medidos en el mismo banco. Aquí arriba la raíz figuraba con 17: son 18.)

**Da lo mismo que antes, bit a bit:**
- **La cota, demostrada:** `tools/sh4_fdiv/mktab.py` arma la tabla y comprueba, con la misma aritmética entera de la
  unidad, cada uno de los 2^23 divisores (la cota no depende del dividendo) y de los 2^24 radicandos.
- **La unidad** (`sim/sh4/run_fdiv.sh`), contra la anterior y contra el PC, al par y hacia cero: 184.556.104 divisiones (todos
  los divisores, con cocientes pegados a 1, a 2, a un punto medio y a un número exacto, y al azar), 37.748.968 raíces y
  37.748.968 `fsrra` (todas las mantisas de un exponente par y uno impar, todos los exponentes y los casos especiales).
  Ninguna distinta del PC ni, en la parte que se comparó con ella, de la unidad anterior.
- **Dentro de la CPU** (`sim/sh4/run_fdivcpu.sh`): 240 programas al azar de unas 3.000 instrucciones de la FPU, la mitad
  divisiones y raíces, con unas 100.000 interrupciones en relojes al azar cuyo manejador también divide. Con la unidad
  nueva y con la anterior quedan iguales todas las palabras guardadas y los registros del final. Tres errores puestos a propósito
  (el aviso un reloj antes, un redondeo mal en uno de cada 64 divisores, sin cancelar) los detecta.
- **En los juegos:** en las corridas con la división anterior, el banco compara además cada resultado de las dos: ninguno
  distinto en Crazy Taxi (demostración y carrera) ni en Power Stone.
- Las 122 pruebas de HS3, `run_cachetb.sh` (27 de 27), `run_divirq.sh` y `sim/dc/lint.sh` pasan.
- **Las pruebas de sh4zam** (2027-01-01, con la cadena `sh-elf` instalada tras el "Sí, instálalo" del dueño; el arnés de
  `claude/sh4zam` ya está en esta rama): las cinco suites cortas pasan sin fallas, los mismos 454 casos que en la corrida
  anterior, al par y hacia cero. `fpu_chip` da línea por línea lo mismo que con la v0.4 (FIPR y FTRV iguales al chip). `fpu_clk`,
  medido por un programa dentro de la CPU: `fdiv` de 19 a 8 relojes, `fsqrt` de 20 a 7, `fsrra` de 36 a 13 y un vértice
  completo de 51 a 40; las demás instrucciones cuestan lo mismo. Tabla en `docs/sh4zam.md`.

**Lo que gana, medido en el simulador** (la versión para medir con las dos divisiones dentro, desde los estados guardados de
la raíz; "antes" es la v0.4, y repite exacta la cuenta de ayer, 6.346.506 instrucciones):

| | Antes (v0.4) | Con la división y la raíz nuevas |
|---|---|---|
| Crazy Taxi, demostración, campos 2300 a 2310: instrucciones en los mismos 13,2 millones de relojes | 6.346.506 (IPC 0,480) | 7.335.936 (IPC 0,555, +15,6 %) |
| Crazy Taxi, demostración, campos 2300 a 2460 (2,7 s): imágenes | 51 (19 por segundo) | 61 (23 por segundo, +20 %) |
| Crazy Taxi, carrera, el taxi quieto, campos 2900 a 3000 (1,7 s): imágenes | 36 (22 por segundo) | 47 (28 por segundo, +31 %) |
| Power Stone, primera pelea, campos 2300 a 2310: instrucciones | 7.607.910 | 7.930.183 (+4,2 %) |
| Power Stone: trabajo de la CPU por imagen (fuera de su bucle de espera) | 26,7 ms | 25,8 ms (−3,5 %) |
| Power Stone: imágenes por segundo | 30 | 30 |

- Por segundo de la demostración: 19 y 20 imágenes antes, 25 y 20 ahora. La escena del mismo campo no es la misma en las
  dos, porque el juego con la CPU más rápida va adelantado; por eso la cifra buena es la del tramo entero, y es una muestra
  corta. La de la carrera compara la misma cámara quieta.
- En Crazy Taxi gana más que lo calculado (un techo de ~6 % con la raíz en 10 relojes): la raíz baja a 5, y cuenta cada
  una de las que pide la función de distancia.
- Power Stone sigue en 30: para subir de ahí el dibujo y la CPU tienen que caber los dos en un campo (`docs/medir.md`).
- El simulador lleva la CPU a 72 MHz y la placa a 73,6.

**El espacio, estimado** (Yosys con las celdas del Cyclone V, las dos unidades solas; Quartus dirá):

| | Unidad anterior | Unidad nueva | El core entero, contando el cambio |
|---|---|---|---|
| LUT (Yosys) | 556 | 387 | |
| ALM | 588 en Quartus (v0.3, semilla 3) | ~250 a 400 (estimado) | unos 200 a 300 menos de los 40.392 |
| DSP | 1 | 5 | 97 de 112 (hoy 93) |
| Bloques de RAM (M10K) | 0 | 3 | 537 de 553 (hoy 534) |

La anterior ocupaba en Quartus 904 ALUT y 491 registros, más que en Yosys. De los 319 registros de la nueva, unos 120
quedan dentro de los propios bloques DSP.

**Los tiempos, estimados** (`tools/timing/profundidad/retardos.py`, retardos típicos de los informes de este core, ajustados
para que la ruta más larga de la unidad anterior dé 13 ns): la más larga de la nueva da 10,4 ns (de la tabla al primer
multiplicador), contra 13,0 de la anterior y 13,58 de período. La unidad en sí tiene menos riesgo que la que reemplaza. El riesgo
que queda es el de siempre: cambiar la lógica mueve la colocación de todo lo demás, y otra ruta puede pedir otra semilla.
Hay que comprobar en el informe de síntesis que la tabla quedó en 3 M10K y la unidad en 5 DSP.

**Recomendación:** compilarla. Da más que cualquiera de las mejoras de la tabla de arriba, ocupa menos que lo que hay hoy y
su ruta más larga es más corta. El espacio que libera acercaría la FPU encadenada (200 a 400
ALM), que no cabía. Compilar y unir a `main` lo decide el dueño.

**La compilación (2027-01-01, el dueño, `C:\dc-fdiv`, rama en b5d2689, semilla 5): no cumple los tiempos; no se instala.**
Informes en la carpeta del proyecto, `quartus-2027-01-01-fdiv-semilla5/` (`semillas.txt`, `Dreamcast.fit.summary`,
`Dreamcast.fit.rpt.gz`), fuera de git.

| | v0.4 (semilla 5) | División con tabla (semilla 5) |
|---|---|---|
| Sistema (81 MHz), setup | +0,077 ns | **−0,759 ns** (TNS −35,363) |
| CPU (73,6 MHz), setup | +0,247 ns | **−0,015 ns** (TNS −0,017) |
| Hold, el peor | +0,128 ns | +0,249 ns |
| ALM | 40.392 (96 %) | 39.718 (95 %) |
| M10K | 534 | 537 |
| DSP | 93 | 97 |

- **El espacio sale como se esperaba o mejor:** 674 ALM menos que la v0.4. `sh4_fdiv` usa 194,7 ALM, 5 DSP y 3 M10K; la unidad
  anterior usaba 588 (v0.3, semilla 3).
- **Lo que dice el informe del ajuste, comparado con el de la v0.3 semilla 3** (el único reciente que tenemos entero; aquella
  fallaba el sistema por −0,180): no está más apretado. Cableado medio 55,6 % contra 56,5 %, pico 77,6 % contra 79,4 %, 4.172 LAB
  contra 4.189, y el mismo retardo agregado por el hold (1,1 %). Las cinco multiplicadoras nuevas quedaron juntas en la columna
  X20 (Y10 a Y18), al lado de la FPU. Los módulos del sistema ocupan lo mismo que antes, con diferencias de decenas de ALM.
- **Lo que no decía:** qué ruta del sistema falla. −0,759 es peor que cualquiera de las semillas compiladas desde los arreglos
  de tiempos del sistema (la peor de las ocho de `claude/v0.3-tiempos` dio −0,280, `claude/fsqrt` −0,286 y la peor de
  `claude/medir` −0,512), así que se sacaron las rutas antes de gastar otra semilla.

**Las rutas de la semilla 5** (`rutas.tcl`, los ocho archivos `cpu_` y `sys_` en la misma carpeta): **es la colocación, no la
división.** `sh4_fdiv` no sale en las 100 peores de la CPU ni en las del sistema, y el rtl del PowerVR es igual al de la v0.4.

| Reloj | Rutas que fallan | De | A | La peor | Cable |
|---|---|---|---|---|---|
| Sistema | 38 | `holly_pvr` `bg_dv` (el fondo del cuadro tiene profundidad) | `aw2d_core` `p9_z` (profundidad del píxel) | −0,759 | 65 %, 7 niveles |
| Sistema | 44 | `aw2d_core` `cb_need_q` (hace falta un libro de códigos VQ) | `aw2d_tex` `rq` (cola de pedidos a la memoria) | −0,687 | 70 %, 6 niveles |
| Sistema | 1 | `aw2d_tex` `f_a[2][18]` | `aw2d_tex` `rq[3][4]` | −0,109 | |
| CPU | 1 | etiqueta de la caché de datos | `rsp_rdata[2]` | −0,015 | 62 % |
| CPU | 1 | `ma_seq` `req_sent_agu` | `ifid.pc[11]` | −0,002 | 61 % |

- En la primera, un solo cable de 2,65 ns cruza de X19 Y44 (`holly_pvr`) a X39 Y68 (`aw2d_core`). En la segunda, dos cables de
  2,3 ns van y vuelven entre X45 Y67, X33 Y47 y X42 Y56. El ajustador dejó lejos partes que se hablan en un solo reloj.
- No son rutas nuevas: `bg_dv` salía en el informe del 24 de diciembre y `cb_need_q` en los del 22 y el 23. Por eso también hay
  un plan B, abajo.
- **Lo que siguió:** las semillas 3, 1, 2 y 4 en `C:\dc-fdiv` (`tools\timing\semillas.bat "C:\intelFPGA_lite\17.0\quartus\bin64" 3 1 2 4`),
  sin cambiar nada.

**Las otras semillas** (mismo rtl; `quartus-2027-01-01-fdiv-semillas/semillas.txt` en la carpeta del proyecto, fuera de git):

| Semilla | Sistema (81 MHz) | CPU (73,6 MHz) | |
|---|---|---|---|
| 1 | +0,349 ns | −0,048 ns (TNS −0,082) | falla solo la CPU |
| 2 | −0,163 ns (TNS −0,322) | −0,048 ns (TNS −0,048) | fallan las dos |
| **3** | **−0,005 ns** (TNS −0,014) | **+0,287 ns** | la mejor: para probar en la placa, no para publicar |
| 4 | −0,044 ns (TNS −0,084) | −0,227 ns (TNS −2,550) | fallan las dos |
| 5 | −0,759 ns (TNS −35,363) | −0,015 ns (TNS −0,017) | fallan las dos |

**Ninguna de las cinco cumple todo.** En todas, los demás relojes y el hold quedan en positivo (hold, el peor +0,218; recovery +4,792;
removal +1,141). La v0.3 con sus arreglos cerró una de ocho semillas.

- **Cada reloj cumple por separado, nunca los dos a la vez:** el sistema solo en la 1 (+0,349) y la CPU solo en la 3 (+0,287).
  El mismo rtl da las dos cosas, así que hay margen para una semilla que cumpla; no se sabe cuántas harían falta.
- **El plan B no alcanza solo:** arregla rutas del PowerVR, pero la CPU falla en cuatro de las cinco (por 0,015 a 0,227), y el plan B no la toca.
  En la semilla 1, por ejemplo, no cambiaría nada.
- **Las rutas de la semilla 4** (`quartus-2027-01-01-fdiv-semillas/semilla4_rutas/`): en el sistema fallan dos, de `sb24[21]` a `p9_z`
  (−0,044 y −0,040). `sb24` lleva `dbuf`, el número del cuadro que se dibuja, así que es la misma ruta del fondo que falló en la
  5, por otro extremo. El siguiente grupo del sistema queda en +0,297. En la CPU fallan 24: 17 de `fwd_dep_a` a `ifid_ptgt` e
  `ifid.pc` (−0,227), 6 de la etiqueta de la caché de datos a `fetch_pc` y `br_mode_agu` (−0,076) y 1 de `fpscr_r` a `r_t_agu`
  (−0,013). `sh4_fdiv` no sale en las 100 peores.

- En la 3, los demás relojes cumplen: hold, el peor +0,232; recovery +4,792 y removal +1,686 (CPU); ancho de pulso +0,617. La CPU
  queda con más margen que en la v0.4 (+0,247). Pasar el sistema de −0,759 a −0,005 sin tocar el rtl confirma que la falla
  de la 5 era de colocación.
- **En la placa:** se le propuso al dueño copiar la 3 como `Dreamcast_fdiv_20270101.rbf`, al lado de la v0.4, y comparar Crazy Taxi a
  73,6 MHz (fluidez, imagen y partida guardada). Falta su resultado. El −0,005 es del modelo lento a 100 °C.
- **Para publicar** hace falta una semilla que cumpla todo.

**Plan B (2027-01-01), por si ninguna semilla cumplía.** Dos registros en el PowerVR, sin tocar la CPU. La parte 1 ya está hecha (abajo) y la 2 sigue
en papel; las holguras de abajo salen de restar tramos a las rutas de esta semilla, sin recolocar.

1. **El fondo del cuadro, registrado antes de `aw2d_core`** (`holly_pvr.sv`, donde se instancia `u_core`).
   - Hoy `bg_depth` llega como `bg_dv[dbuf] ? bg_depth[dbuf] : 0`, dos niveles de lógica y el cable largo, en el mismo reloj que la
     comparación de profundidad. El arreglo es un registro `bgz_q` con ese valor, y otro igual para `bg_argb`, que tiene la misma forma.
   - **La imagen no cambia:** `dbuf` solo cambia al empezar un dibujo (`swap_now` y `go_r` exigen `!rendering`) o cuando ya
     terminó (`!c_busy`). Cambia en el mismo flanco que sube `c_start`; el registro queda listo un reloj después, y el núcleo
     lo usa por primera vez dos relojes después (`ezc_busy`, al limpiar la copia de profundidades).
   - **Único caso con diferencia:** un juego que repite STARTRENDER sobre el mismo cuadro mientras se dibuja reescribe su fondo a
     medio dibujo; ese cambio se vería un reloj más tarde. Hoy ese cambio ya cae en un píxel cualquiera.
   - **Costo:** 64 registros y casi ningún ALM (cada bit cabe con el multiplexor que ya existe). Ningún reloj más por cuadro.
   - **Gana:** quita 2,5 ns de la ruta; con el mismo cable largo pasaría de −0,759 a cerca de +1,7.
2. **El pedido del libro de códigos, decidido un reloj antes** (`aw2d_tex.sv`).
   - Hoy, en un reloj: `cb_need` elige la dirección, se compara con 16 etiquetas, se decide si falta (`cb_start`), se
     concede (`cb_grant`) y se escribe `rq`. El arreglo guarda la decisión y la dirección (`want_q`, `want_a`), y
     `cb_grant`, `cb_tag` y `rq` salen de ahí. `cb_ready` se queda como está.
   - **El cuidado que hace falta:** registrarlo sin más puede dañar la imagen. Un pedido adelantado de la primitiva siguiente
     (`cb_hint`) podría concederse justo en el reloj en que la primitiva actual encuentra su libro (`cb_ready`), cuando
     `cb_cur` todavía no lo protege, y borrarlo mientras se dibuja. Hoy no pasa, porque con `cb_need` arriba la dirección es la
     de la primitiva actual. Se evita guardando quién pidió (`want_need`) y concediendo solo si `want_need == cb_need`.
     También hay que borrar `want_q` en `rst`, en `flush` y en el reloj en que se concede.
   - **La imagen no cambia;** el tiempo sí, apenas: cada libro empieza a cargarse un reloj más tarde, sobre una carga de 256
     palabras.
   - **Costo:** unos 23 registros y pocos ALM. **Gana:** parte la ruta en dos de unos 6,5 y 6 ns, contra 12,3 disponibles.
   - **Lo descartado:** comparar las dos direcciones en paralelo y elegir al final (Shannon) no cambia ningún reloj, pero pide otros 16
     comparadores de 21 bits, unos 100 ALM o más, y gana menos.
3. **Lo que no cubre:** `f_a` a `rq` (−0,109) y las dos de la CPU (−0,015 y −0,002). Son de un solo bit y por poco; quedan para la semilla.

- **Riesgo:** bajo en el primero, medio en el segundo por el cuidado de arriba.
- **Cómo se probaría antes de compilar:** las imágenes de Crazy Taxi, Power Stone y la BIOS iguales cuadro a cuadro a las de hoy en el
  simulador, y una comprobación en el banco de que nunca se conceda un libro en el reloj de `cb_ready`, ni sobre el que se
  está dibujando. Después, otra síntesis y semillas desde cero.
- **Lo decidido (2027-01-01):** con la semilla 4 fallando también en la ruta del fondo, se hizo la parte 1. La 2 (el libro de códigos) queda en
  papel: solo falló en la semilla 5 y es la de más riesgo.

**La parte 1, hecha (2027-01-01):** `holly_pvr.sv` guarda el color y la profundidad del fondo en `bga_q` y `bgz_q`, un reloj antes de
`aw2d_core`. Va en un commit propio; se revierte solo, sin tocar la división.

- **La ruta queda cortada:** `dbuf`, `bg_dv`, `bg_av` y las dos MLAB ya solo llegan al núcleo por esos registros. `sb24` también entra como
  `hdr_base`, pero de ahí solo va al registro `lm_addr`.
- **Comprobación reloj a reloj** (`BGQ_CHECK=1 sim/dc/build.sh`): mientras el núcleo dibuja, el fondo registrado es siempre igual al directo.
  Como es la única señal que cambia, todo lo demás sale igual, y en el mismo reloj.

| Corrida | Cuadros comparados | Distintos | Dibujos | Relojes dibujando | Con el fondo distinto |
|---|---|---|---|---|---|
| BIOS, desde el encendido (logo y animación) | 320 | 0 | 359 | 81.480.579 | 0 |
| Crazy Taxi, demostración (campo 2300) | 60 | 0 | 52 | 34.962.759 | 0 |
| Crazy Taxi, carrera (campo 2900) | 40 | 0 | 34 | 27.268.210 | 0 |
| Power Stone, primera pelea (campo 2300) | 40 | 0 | 40 | 30.349.174 | 0 |

- Antes y después salen del mismo árbol, con la única diferencia de `holly_pvr.sv`. También dan las mismas instrucciones y los mismos relojes
  en las cuatro corridas, y en la demostración las 7.335.977 líneas de la traza de instrucciones (campos 2300 a 2311) son iguales. `sim/dc/lint.sh` pasa.
- En estos juegos el fondo casi no cambia: con un error puesto a propósito (el registro un reloj tarde), la comparación de valores lo señaló una
  sola vez en 10 campos. Por eso la comprobación también cuenta si el cuadro o su fondo cambian mientras el núcleo dibuja, tengan el valor que
  tengan: 0 veces en las cuatro corridas, con 485 dibujos.
- **Sin cubrir:** el caso de un juego que repite STARTRENDER sobre el cuadro que se está dibujando no salió en estas corridas.
- **Lo que no arregla:** la CPU, que falló en cuatro de las cinco semillas. Quita del sistema la ruta que falló en la 4 y en parte de la 5; en la
  3 (−0,005) y la 2 (−0,163) no se sacaron las rutas, así que no se sabe si era la misma.

**Para compilarlo** (en `C:\dc-fdiv`, ya clonada). Primero se guarda lo anterior, con el `.rbf` de la semilla 3, porque las semillas nuevas
reemplazan esos archivos:

1. Guardar los resultados de antes:

```
ren C:\dc-fdiv\output_files output_files_antes
```

2. Entrar:

```
cd /d C:\dc-fdiv
```

3. Traer el arreglo:

```
git pull
```

4. Compilar:

```
tools\timing\semillas.bat "C:\intelFPGA_lite\17.0\quartus\bin64" 3 5 1 2
```

Y subir `output_files\semillas.txt`. El orden es una apuesta: la 3 es la que más cerca quedó y la 5 cerró la v0.3 y la v0.4, pero al cambiar el
rtl cada semilla coloca distinto. Cada una se guarda al terminar. La semilla 3 de antes queda en `output_files_antes\semilla_3\Dreamcast.rbf`,
para probarla en la placa.
Si se va la luz, se borran `db` e `incremental_db` (pasos, abajo) y se compila con las que falten.

**Las semillas con el arreglo (2027-01-01, el dueño, `C:\dc-fdiv`, rama en 800417b): la semilla 1 cumple todos los tiempos.** Informe en
la carpeta del proyecto, `quartus-2027-01-01-fdiv-fondo/semillas.txt`, fuera de git.

| Semilla | Sistema (81 MHz) | CPU (73,6 MHz) | Hold, el peor | |
|---|---|---|---|---|
| **1** | **+0,333 ns** | **+0,222 ns** | +0,091 | **cumple todo** |
| 3 | −0,009 ns (TNS −0,010) | +0,173 ns | +0,236 | falla el sistema por poco |
| 5 | −0,367 ns (TNS −2,127) | +0,023 ns | +0,151 | falla el sistema |
| 2 | | | | no salió en el archivo |

- En la 1, todo lo demás queda en positivo: recovery +5,633, removal +1,347 (CPU), ancho de pulso +0,617. Para comparar, la v0.4 dio +0,077 en el
  sistema y +0,247 en la CPU.
- La CPU cumple en las tres, y antes del arreglo solo cumplía en una de cinco. El arreglo no toca la CPU y cada semilla coloca distinto, así que
  tres semillas no bastan para decir que sea por él.
- No se sabe en qué rutas falla el sistema en la 3 y la 5: no se pidieron, porque la 1 cumple.
- **Lo que sigue:** probar la 1 en la placa (`Dreamcast_fdiv_20270101.rbf`) y guardar su `.rbf` y su `Dreamcast.fit.summary`, que faltan. Unirla a
  `main` y publicarla lo decide el dueño. La versión para medir con estos cambios es la rama `claude/medir-fdiv` (`docs/medir.md`).

**Cómo se compiló** (una semilla, la 5, la que cerró la v0.3 y la v0.4). En la ventana de comandos (cmd) de Windows:

1. Bajar la rama a una carpeta nueva:

```
git clone -b claude/fdiv-dsp https://github.com/K470r/DreamCast-MiSTer C:\dc-fdiv
```

2. Entrar:

```
cd /d C:\dc-fdiv
```

3. Compilar:

```
tools\timing\semillas.bat "C:\intelFPGA_lite\17.0\quartus\bin64" 5
```

Subir tres archivos: `output_files\semillas.txt`, `output_files\semilla_5\Dreamcast.fit.summary` y
`output_files\Dreamcast.fit.rpt` (este dice si la tabla quedó en 3 M10K y la unidad en 5 DSP). No instalarla antes de revisar los tiempos.

**Si se va la luz a mitad:** terminó solo si existe `output_files\semilla_5\Dreamcast.rbf` y `output_files\semillas.txt` tiene la línea
"semilla 5" con sus números. Si no, lo que quedó en `db` puede estar dañado: se borra y se empieza de nuevo la compilación
(la carpeta bajada sirve; si el corte fue durante el paso 1, borrar `C:\dc-fdiv` y repetirlo):

1. Entrar:

```
cd /d C:\dc-fdiv
```

2. Borrar la base a medias:

```
rmdir /s /q db
```

3. Y la otra (si dice que no la encuentra, no importa):

```
rmdir /s /q incremental_db
```

4. Compilar otra vez:

```
tools\timing\semillas.bat "C:\intelFPGA_lite\17.0\quartus\bin64" 5
```

**Cómo se repite la medida:** `FDIV_AB=1 MEDIR=1 BDIR=obj_ab sim/dc/build.sh` en la rama `claude/medir-raiz` con este cambio encima,
`sim/dc/tools/estado_viejo.py obj_m2 obj_ab __DOT__u_fdiv__DOT__=__DOT__u_fdiv__DOT__u_old__DOT__` para que lea los
estados de ayer, `make -C obj_ab -f Vtb_dc_top.mk`, y `dcsim --restore cd_2300 --fields 220 --trace-pc 2300 2311 --fdiv
antes` (o `nueva`). `--fields` cuenta desde el estado. Los estados, en la carpeta del proyecto (`sim-estados/`), nunca en git.

## Idea para más adelante: más periféricos en el HPS (2027-01-01, del dueño)

El dueño la dejó "como nota aparte, no para este intento si no es conveniente": usar el HPS (el ARM de la placa) para mandos,
VMU, salidas de video, periféricos, módem, LAN y otros dispositivos, y dejar en la FPGA solo el SH-4, el AICA y los demás
chips de la Dreamcast. Preguntó si el core se seguiría manejando desde el menú de MiSTer. **No es para ahora.** Lo que se le respondió:

- **Sí se seguiría manejando desde el menú**, porque ese menú ya es un programa del HPS.
- **En parte ya es así:** el HPS lee los mandos y los discos y guarda el VMU y la flash en la SD. La FPGA conserva los
  registros que ve el juego, y esa parte no se puede mover.
- **Lector, mandos, VMU, flash en la SD y reloj** ocupan unos 2.200 ALM, el 5 % del chip (ajuste de la v0.3, semilla 3:
  `dc_gdrom` 1.155, `holly_maple` 461, `dc_vmu_sd` 222, `dc_flash_sd` 178, `dc_rtc` 83). Pasar más al HPS liberaría cerca de
  la mitad: es una estimación, sin diseñar.
- **Módem y LAN** son los mejores candidatos: el HPS pondría la red y la FPGA solo los registros del adaptador.
- **El video se queda en la FPGA:** la salida RGB necesita tiempos exactos. El escalador y el HDMI ya no están en el core.
- **Da espacio, no velocidad.** Lo grande es el SH-4 (13.000 ALM), el PowerVR (13.900) y el AICA (5.300), que no conviene
  pasar al HPS. El espacio liberado podría servir para encadenar las sumas y los productos de la CPU.

## Pendiente al final: discos CDI (2026-12-25)

El dueño quiere soporte de discos CDI, después de todo lo demás. Lo que haría falta (`hps/dc_disc.cpp` hoy arma un CD
con una sola sesión, rechaza las pistas MODE2_RAW y no lee `.cdi`): leer el formato CDI, varias sesiones, modo 2 forma
1, el formato CD-XA (0x20) en el TOC y la sesión, y revisar la respuesta 0x71 y el arranque de un CD por la BIOS. Sirve
igual para un CDI pasado a CHD.

## Velocidad de los juegos (2026-12-29)

**Lo visto en la placa** (`docs/compatibilidad.md`): Power Stone, Marvel vs. Capcom 2, Crazy Taxi y Virtua Tennis
arrancan y se ven bien, pero van más lentos que en la consola, a ojo: del 50 al 90 % en el juego, los menús casi a
velocidad normal. Sin medir, con la CPU a 73,6 MHz (sin overclock, confirmado por el dueño). Falta la prueba a 90 MHz.

**Con el reloj subido** (Virtua Tennis, a ojo del dueño, 2026-12-29): a 90 MHz va algo más rápido, pero poco; entre
90 y 101 casi no cambia; a 115,7 MHz el juego se rompe con gráficos erróneos (el diseño no está comprobado a ese reloj).
Lo que sugiere, sin medir: la CPU no es lo único que frena ese juego. Tres cosas lo explican juntas o por separado:
(1) el renderizador, que va con el reloj del sistema (81 MHz) y no sube con el de la CPU; (2) la memoria: un fallo de
caché espera lo mismo en nanosegundos en la DDR3, así que con más MHz la CPU gana menos que el 22 o el 37 %; (3) el
salto por campos enteros: un cuadro que no cabe en un campo tarda dos, y una CPU algo más rápida solo se ve en los
cuadros que pasan a caber en uno, de modo que una ganancia real puede no notarse hasta cruzar ese límite. Para
separar las tres hay que medir (abajo).

**Lo que dicen las mediciones de los cores de origen** (`docs/system.md`, con la versión de depuración en la placa):
en NAOMI y Atomiswave los juegos lentos lo son porque la CPU no termina un cuadro en un campo. El SH-4 de la consola va
a 200 MHz; aquí va a 73,6 MHz y gasta de 1,4 a 2,3 relojes por instrucción según el juego (KOF XI 1,74, Samurai
Shodown VI 1,88, Isuka 1,80 tras leer hacia abajo en la caché L2, Metal Slug 6 1,90), o sea unos 30 a 50 millones de
instrucciones por segundo. Un cuadro que no cabe en un campo se muestra en el siguiente, y el juego va a la mitad en
esos tramos. En las escenas 3D (Rumble Fish, Dolphin Blue) también limita el renderizador: 1,4 campos por imagen. Que
los menús vayan bien y el juego no encaja con eso: el menú pide poco a la CPU y al renderizador. Para la Dreamcast,
con juegos casi todos en 3D, falta medir qué pesa más en cada uno: la CPU, la memoria (la caché L2 y la DDR3) o el
dibujo.

**Cómo medir los cuadros por segundo en la placa:**

1. Sin compilar: la versión de depuración de los cores de origen (`AW_DBGLOG`, `rtl/dbg_log.sv`, `tools/board/`)
   escribe en cada campo los contadores de la CPU (relojes, instrucciones, aciertos y fallos de la caché L2) y del
   renderizador en un anillo de la DDR3 que se lee por SSH (`tools/board/awslow.py`). Es lo más completo, pero hay que
   compilarla y en la Dreamcast no cabe tal cual (la FPGA va al 96 %): habría que sacar algo mientras se mide, por
   ejemplo el audio de CD, en una compilación aparte solo para medir.
2. Un contador pequeño: campos, STARTRENDER y cambios de búfer de pantalla, tomados cada segundo y leídos por el
   programa MiSTer por el canal de subida que ya usa la NVRAM (`ioctl_upload`, otro índice), que los escribe en
   `logs/dreamcast_fps.log` junto al registro de lecturas del disco. Estimado: unos 100 ALM (tres contadores de 16 bits,
   sus copias y la elección de bytes). Dice cuántas imágenes por segundo salen, no por qué.

**Mejoras posibles, por ganancia, espacio y riesgo** (sin probar; el orden de prioridades lo decide el dueño):

| Mejora | Ganancia | Espacio | Riesgo |
|---|---|---|---|
| Subir el reloj de la CPU en el OSD ("CPU clock": 90, 101 o 115,7 MHz) | hasta +22, +37 o +57 % de CPU donde ella limita; en NAOMI, KOF XI pasó de 56-72 % de campos con imagen a 90 MHz a 72-79 % a 101 | ninguno: ya está en el core | el diseño solo se comprobó a 73,6 MHz: puede colgarse o mostrar fallos (el propio OSD lo advierte); se prueba sin compilar |
| Medir primero (contador o versión de depuración) | ninguna por sí sola: dice qué arreglar | 100 ALM el contador; la de depuración, una compilación aparte | bajo |
| Menos relojes por instrucción (la caché L2, las lecturas por adelantado, la predicción de saltos) | del 5 al 10 % por cada mejora, a juzgar por las de NAOMI | M10K (quedan 20) y ALM | medio |
| Un reloj base más alto para la CPU (cortar el camino del avance de EX al pedido de instrucciones en `int_pipe`) | +10 % (81 MHz falló por 0,8 a 1 ns en NAOMI) | moderado | alto: cambio grande en la CPU, un reloj más por salto tomado |
| El lado 3D del renderizador, si la medida dice que limita (Crazy Taxi es el candidato) | desconocida | alto | alto |

Para cualquiera de las tres últimas hace falta espacio: el VMU espera también. Las opciones de quitar funciones están
en "Opciones para que quepa".

**Medido en el simulador (2026-12-31, `docs/medir.md`, "Los juegos del dueño en el simulador")**: en la primera pelea
de Power Stone salen 30 imágenes por segundo (una cada dos campos), y ni la CPU ni el renderizador caben en un campo:
la CPU trabaja unos 26 ms por imagen (casi la mitad esperando a la memoria y a la FPU, sobre todo en el bucle de los
vértices) y el dibujo tarda unos 20. Para llegar a 60 harían falta las dos cosas: la CPU un 55 % más rápida y el
renderizador un 20 %. En la demostración de Crazy Taxi salen de 12 a 18 imágenes por segundo y frena solo la CPU
(unos 70 ms por imagen contra unos 20 de dibujo): la mitad del tiempo calcula distancias, y la raíz cuadrada de la FPU
(30 relojes, un bit por reloj) es por sí sola el 21 % de los relojes. La pantalla amarilla tras "Arcade" dura unos 6 s
y sigue sola.

**La versión para medir (abajo), su primera compilación que pasa el análisis (2026-12-31, semilla 3, e8a1dbb, `C:\dc-medir`):** coloca pero no cumple,
sistema −0,368 ns (TNS −0,539) y CPU −0,208 (TNS −0,856); los demás relojes y el hold cumplen. Falta su
`Dreamcast.fit.summary`. Informe en `quartus-2026-12-31-medir/semillas.txt`; detalles en `docs/medir.md`. No instalarla;
lo siguiente son las semillas 1, 2, 4 y 5.
Las semillas 5, 1, 2 y 4 (2026-12-31) tampoco cumplen todo; la mejor es la 5 (sistema +0,049, CPU −0,054, TNS
−0,280), sugerida solo para medir y sin publicar. Ocupación de la 4: 40.068 ALM (96 %), 534 de 553 bloques de RAM. La
tabla está en `docs/medir.md`; los informes en `quartus-2026-12-31-medir/semillas_3_5_1_2_4/`.

**La versión para medir (propuesta del 2026-12-30; el dueño eligió quitar el VMU y quedó escrita en la rama `claude/medir`, `docs/medir.md`, con sus pruebas en el simulador).** Una rama aparte, solo para
medir, que no reemplaza la versión que el dueño tiene puesta. Una línea de números sobre la imagen, abajo, que se
prende y se apaga en el OSD ("Medir velocidad", el bit libre `status[19]`), puesta al día unas tres veces por segundo:

| En pantalla | Qué es | De dónde sale |
|---|---|---|
| IMG | imágenes nuevas por segundo (0 a 60 en NTSC) | los STARTRENDER, contados durante 60 campos |
| DIB | % del tiempo que el renderizador está dibujando | `holly_pvr` `snap_hold` (un dibujo en marcha), relojes del sistema |
| MEM | % del tiempo que la CPU espera a la memoria principal | su bus: un pedido no tomado o una lectura sin su primer dato (como `AW_DBGWAIT`) |
| TA | % del tiempo que la CPU espera al TA (el envío de triángulos, de 10000000 a 13FFFFFF) | igual, por zona |
| IPC | instrucciones terminadas por cada 100 relojes de la CPU | `ret_valid` |

Cómo se lee: con IMG baja y DIB cerca de 100, frena el dibujo; con DIB baja y MEM alta, la memoria; con las dos bajas,
el cálculo de la CPU. Los porcentajes salen sin dividir: cada medida cuenta durante una ventana de 100 × 2^19 relojes
de su reloj (0,71 s con la CPU a 73,6 MHz, 0,65 s el sistema a 81) y el porcentaje es la cuenta corrida 19 bits. Así
vale con cualquier reloj de la CPU del OSD. Los números se pasan a decimal de a uno, con una letra de 5 × 7 puntos
(dígitos y unas pocas letras) hecha para este core.

Espacio estimado, sin compilar: unos 300 ALM (los contadores y sus copias, unos 100; el texto y la letra, de 150 a
200). La v0.3 deja 2 LAB libres, así que hay que quitar algo mientras se mide. Candidatos, por lo que liberan:

1. El VMU (unos 470 ALM): en esa versión no se guarda; la velocidad no cambia (solo usa la DDR3 al guardar).
2. El audio de CD (500 a 800 ALUT, estimado): sin la música de las pistas de audio; su lectura de la SD y de la DDR3
   deja de competir, así que la medida podría salir algo mejor que en la versión normal.
3. La flash en la SD (171 ALM): la BIOS pide la fecha en cada arranque; seguramente no alcanza sola.

Sugerencia: quitar el VMU, porque libera más, está medido y no toca la velocidad.

## Release v0.1 (2026-12-29)

Primer release, versión de prueba, pedido por el dueño: `Dreamcast.rbf` (semilla 3 de 036fe39) y el programa `MiSTer`
con el soporte de discos, con sus sumas, sin BIOS, flash ni juegos. Detalle en `docs/release-v0.1.md`. Desde la sesión
de Claude GitHub no deja crear releases, así que lo publica el dueño en la página de Releases, con la etiqueta `v0.1`
sobre `main` y las notas preparadas.

## Primer juego en la placa (2026-12-25)

- **Qué se probó:** el .rbf de la semilla 3 de 036fe39 (`claude/fase2-sin-videocalc`) con el programa MiSTer del
  soporte de discos (SHA-256 d9c60e91...), en el MiSTer del dueño por SCART RGB a un CRT, con el disco de prueba
  (Yukawa, GDI) en `games/Dreamcast/Yukawa`. Video y cuadros en `dreamcast-fpga/placa-2026-12-25/` (fuera de git).
- **Qué funcionó:** la animación de arranque con su sonido, el menú de la BIOS y, con el disco cargado por "Load disc"
  y después "Reset" en el OSD, el arranque directo al juego. Es el primer juego que corre en el core en la placa: el
  camino entero (Main_MiSTer, la SD, el bloque de información, las lecturas de bloques, el GD-ROM del core) funciona.
- **Qué falla:** con la BIOS ya en el menú, "Load disc" y luego "Juego" (Play): el menú se desvanece, unos 3 segundos
  en negro y vuelve al menú (dos veces en el video, a los 36 y 45 s). No sale la licencia. La BIOS no dice "Please
  insert game disc", así que ve un disco. Causa y arreglo: "El fallo de "Juego" con el disco metido en el menú"
  (2026-12-29); hasta tener una versión con el arreglo, se carga con "Load disc" y luego "Reset" (`docs/instalar.md`).

## La fase 2 cabe (2026-12-25)

`claude/fase2-sin-videocalc` (036fe39: el lector de discos con posiciones de 20 bits y una sola conversión MSF, y el
marco sin `video_calc`, `MISTER_NO_VIDEO_CALC`; los ajustes del Fitter como en 8bf4eea) compilada por el dueño en
`C:\dc-recorte` con las semillas 1 a 4 (`tools\timing\semillas.bat`). Informes en la carpeta del proyecto,
`dreamcast-fpga/quartus-2026-12-25-recorte/` (`Dreamcast.fit.rpt.gz` y `Dreamcast.sta.rpt.gz` de la semilla 4,
`semillas.txt` de las cuatro), fuera de git.

| Semilla | Setup CPU (ns) | Setup sistema (ns) | |
|---|---|---|---|
| 1 | -0,093 | -0,343 | |
| 2 | -0,047 | +0,020 | |
| 3 | +0,051 | +0,159 | cumple todo (hold: sistema +0,241, CPU +0,259; recovery +5,432) |
| 4 | 0,000 | -0,021 | un solo punto en el sistema |

Semilla 4 (la del informe): 40.411 ALM de 41.910 (96 %), 4.181 LAB de 4.191 (sobran 10), 60.428 ALUT, 38.595
registros, M10K 533 de 553, DSP 93 de 112. Frente al ajuste de `claude/fase2-area2` (41.824 ALM, 4.228 LAB): el
texturizador (`aw2d_tex`) queda en 3.911 ALUT en el Fitter (antes 4.944: esta vez la síntesis física le añadió unas
1.050 y no 2.084), `video_calc` 485 menos, el divisor de la FPU 883 (antes 1.126), el lector 1.863 (antes 1.941). Así
que buena parte del ahorro es variación del Fitter y no está asegurada en la próxima compilación: con solo 10 LAB
libres, lo que se añada (la licencia, el VMU) necesita un ahorro firme, como `claude/fase2-tex-d`.

El `Dreamcast.sta.rpt` que se hace con cada semilla trae solo los resúmenes por reloj, no las rutas; para ver las
rutas con menos margen hace falta `tools\timing\rutas.tcl` sobre la semilla que se use. Para instalarla:
`docs/instalar.md` (semilla 3).

## La siguiente versión (preparada, sin compilar, 2026-12-25)

Sobre la que cupo (`claude/fase2-sin-videocalc`, ff393f9):

- `claude/fase2-siguiente`: el arreglo de la pantalla de licencia de SEGA (`claude/licencia`: `fstride` de 11 bits y
  `rsof_n` en `holly_pvr.sv`; unas pocas ALUT) y el texturizador sin síntesis física del Fitter (las tres asignaciones
  de `claude/fase2-tex-d` en `Dreamcast.qsf`).
- `claude/fase2-siguiente-vmu`: lo anterior y el VMU (`claude/vmu`: el VMU en el puerto A, su memoria en la DDR3 y
  `games/Dreamcast/boot2.vhd` en la SD, `VDNUM` 3). La unión no tuvo conflictos; pasan `sim/dc/lint.sh`,
  `run_gdrom.sh`, `run_maple_vmu.sh`, `run_vmu_sd.sh` y `run_flash_sd.sh`.

Arranque completo en el simulador de `claude/fase2-siguiente-vmu` (2026-12-25): 910 campos desde el encendido con el
CHD de Yukawa y un VMU vacío (`--vmu-file`, de `tools/vmu_blank.py`), 0 excepciones, 341 sectores leídos, la pantalla
de licencia de SEGA en el campo 740 y el programa del juego desde el 870, como sin VMU.

Lo que pide el VMU, estimado: `holly_maple` de 649 a 1.357 LUT en Yosys (+708; Yosys cuenta casi el doble que
Quartus: el Maple de hoy son 334 ALUT en Quartus), y `dc_vmu_sd` como `dc_flash_sd` (360 ALUT, 173 registros y un
M10K en Quartus), más el reparto del puerto de la DDR3 en `aw_sys`: unas 800-900 ALUT y 400 registros, unos 550-650
ALM. Con 10 LAB libres en la semilla 4 no cabe sin el ahorro del texturizador; si las asignaciones de tex-d funcionan,
le quitan las unas 1.050 ALUT que el Fitter le añadió en esta compilación (2.084 en la anterior), unos 600 ALM o más.
Queda justo: si no alcanza, la opción del OSD "MiSTer time to flash" (unos 200 ALM) es la siguiente candidata que
decidiría el dueño.

## Opciones para que quepa (2026-12-25)

Meta: 97 % o menos de ALM (unos 40.650) con la fase 2, el VMU (`claude/vmu`) y el arreglo de la licencia
(`claude/licencia`) dentro. 6b62a0e necesita 41.835. Lo que se ve en sus informes: 3.122 ALM con solo registros, 708
perdidos por las entradas de los LAB, unas 3.500 ALUT de lógica que el Fitter crea para los tiempos (2.116 celdas
creadas y 4.450 registros movidos por la síntesis física, 534 registros duplicados); 22 bloques M10K libres; el marco
de MiSTer ya va sin HDMI ni escalador (`MISTER_DEBUG_NOHDMI` y las demás opciones de recorte en `Dreamcast.qsf`); la
depuración (`dbg_log`, `AW_DBGLOG`) no se compila.

Sin quitar funciones:

| Opción | Rama | Ahorro esperado | Riesgo |
|---|---|---|---|
| Empaquetar más registros (`ALM_REGISTER_PACKING_EFFORT HIGH`) | `claude/fase2-area` | medido: unos 10 LAB (4.216 de 4.191, 2026-12-25; no cabe) | tiempos |
| Lo anterior y sin duplicación del Fitter (`PHYSICAL_SYNTHESIS_REGISTER_DUPLICATION OFF`, `ROUTER_LCELL_INSERTION_AND_LOGIC_DUPLICATION AUTO`) | `claude/fase2-area2` | medido: nada (41.824 ALM, 4.228 LAB, semilla 2, 2026-12-25; las mismas 61.963 ALUT y 35.282 registros que 6b62a0e: el Fitter no duplicaba registros; los 534 duplicados son del empaquetado) | ninguno: no cambia el ajuste |
| GD-ROM: posiciones de 20 bits (un FAD de GD-ROM cabe: máximo 549.150) y una sola conversión MSF | `claude/fase2-recorte2` (ca4d3a8, b275ab1); con la variante 2 del Fitter: `claude/fase2-area2-recorte` | Yosys: 3.583 a 3.223 LUT y 1.185 a 1.069 registros en `dc_gdrom`, 2 multiplicadores menos; en Quartus quizá 150-250 ALM | el comando SPI corre un reloj más tarde (siete tras su última palabra); un byte 2 por encima de 0F o un minuto por encima de 232 (fuera de cualquier disco) pierde sus bits altos |
| Memorias en LAB (MLAB) a bloques M10K | no se hace | unos 10 ALM por memoria; casi todas se leen sin registro (el SH-4, `aw_bus`) y no pueden pasar | poco ahorro |

### De dónde salen las ALUT que añade el Fitter (2026-12-25)

Informe del ajuste de `claude/fase2-area2` (semilla 2; `dreamcast-fpga/quartus-2026-12-25-area2/Dreamcast.fit.rpt.gz`):
la síntesis deja 58.487 ALUT y el Fitter usa 61.963 (+3.476; por entradas: +1.919 de 6, +927 de 5, +758 de 3 o menos),
con 516 registros menos. Todo es síntesis física "por rendimiento" (5.093 celdas modificadas, 4.450 registros
movidos, 2.116 creadas, 1.984 borradas). Por módulo (ALUT propias, síntesis y Fitter):

| Módulo | Síntesis | Fitter | Más |
|---|---|---|---|
| `aw2d_tex` (el texturizador del renderizador) | 2.860 | 4.944 | 2.084 |
| `int_pipe` (la CPU) | 6.955 | 7.392 | 437 |
| `holly_pvr` | 2.121 | 2.345 | 224 |
| `aw2d_core` | 5.753 | 5.902 | 149 |
| `sh4_fpu` | 1.621 | 1.699 | 78 |
| el resto | | | unas 500 |

El texturizador tiene 2.078 celdas modificadas, 1.897 registros movidos y 616 celdas creadas por la síntesis física.
Variantes sobre `claude/fase2-recorte2`, con el resto de los ajustes como en 8bf4eea (la que cumplió los tiempos), y la
síntesis física apagada solo en `aw2d_tex` (asignación por instancia en `Dreamcast.qsf`):

| Rama | En `aw2d_tex` | Ahorro posible | Riesgo |
|---|---|---|---|
| `claude/fase2-tex-a` | sin mover registros (`PHYSICAL_SYNTHESIS_REGISTER_RETIMING OFF`) | la parte que venga de mover registros | reloj del sistema: rutas del texturizador con +0,5 ns en 8bf4eea |
| `claude/fase2-tex-b` | sin rehacer la lógica (`PHYSICAL_SYNTHESIS_COMBO_LOGIC OFF`) | la parte que venga de la lógica | el mismo |
| `claude/fase2-tex-c` | las dos | hasta las 2.084 ALUT, unos 1.000 ALM | el mayor de los tres para el reloj del sistema; la CPU no cambia |
| `claude/fase2-tex-d` | las dos y además `ADV_NETLIST_OPT_ALLOWED "NEVER ALLOW"`, la asignación que el manual de QSF de Intel (683084) documenta por instancia en Cyclone V: el Fitter no puede alterar sus celdas | lo de tex-c, aunque Quartus no tome por instancia las dos primeras | el de tex-c; además puede quitar a la síntesis el remapeo de la lógica de `aw2d_tex` (`ADV_NETLIST_OPT_SYNTH_WYSIWYG_REMAP`), y entonces la síntesis misma saldría algo mayor |

En el informe hay que ver que Quartus aplicó la asignación (sección "Ignored Assignments" sin ella) y las ALUT de
`aw2d_tex` en "Fitter Resource Utilization by Entity". Apagar la síntesis física en todo el diseño también le quitaría
las 437 ALUT a la CPU, que es el reloj con menos margen (+0,348 ns en 8bf4eea), por eso no se propone.

El crecimiento de `int_pipe` y de su divisor (`sh4_fpu:u_fdiv`) entre la síntesis de 52b9413 y la de 6b62a0e (6.839 a 6.955
ALUT propias, y 869 a 1.122: unas 290 en total) no viene del código: es el mismo en las dos, el divisor ya va recortado
(`DIVU`: solo división y raíz), y sus máquinas de estados quedaron con la misma codificación. Es variación de la síntesis
de Quartus al cambiar el resto del diseño; no hay arreglo desde el RTL.

Pruebas del recorte del GD-ROM: `sim/dc/run_gdrom.sh` (con pruebas nuevas del modo MSF: seek a 01:02:03, play vacío y
de un sector, que pasan también con el lector anterior), `sim/dc/lint.sh`, 11 niveles lógicos como máximo
(`tools/timing/profundidad`), y el arranque del disco de prueba en el simulador: 910 campos desde el encendido con el
CHD de Yukawa (2026-12-25, `dcsim --gdi`), 0 excepciones, 341 sectores leídos, el programa del juego desde el campo 870
(PC 8C0100F0) y los 92 cuadros guardados (uno cada 10 campos) idénticos a la corrida con de14da5; los mismos relojes y
el mismo PC final (8C06ADA8).

Quitando algo (lo decide Edwin; ahorros estimados, sin medir en Quartus):

| Opción | Ahorro | Qué se pierde |
|---|---|---|
| `video_calc` del marco (`sys/hps_io.sv`): mide el modo de video para el menú de MiSTer. Preparada, sin unir: `claude/fase2-sin-videocalc` (macro `MISTER_NO_VIDEO_CALC` en `Dreamcast.qsf`, sobre el recorte del GD-ROM) | 485 ALUT y 582 registros (síntesis de 6b62a0e), unos 350 ALM | la información de video (resolución, frecuencia) que Main_MiSTer muestra y usa; sin HDMI su uso es poco. Sin probar en placa |
| La opción del OSD "MiSTer time to flash" (`dc_flash_time`, apagada por defecto) | 166 ALUT y 217 registros, unos 200 ALM | el atajo de poner la hora de MiSTer en la flash; la fecha sigue entrando por la BIOS y se guarda en `boot1.vhd` |
| La caché de segundo nivel de la CPU (`sh4_l2`, heredada; la consola no la tiene) | 750 ALUT y 294 registros, unos 500 ALM | velocidad: la CPU espera más a la DDR3 (sin medir cuánto) |
| El divisor aparte de la FPU (`sh4_fpu:u_fdiv`): la división y la raíz en la unidad principal | 869-1.122 ALUT y 432 registros, unos 700 ALM | velocidad en juegos 3D (la división dura 17 relojes y detendría la unidad); cambio grande en `int_pipe`, con riesgo |
| El audio de CD (CDDA): reproducción en el GD-ROM y mezcla en el AICA | unas 500-800 ALUT, 4 M10K, 2-4 DSP | la música en pistas de audio de los discos (muchos juegos la usan) |

## Primera prueba en placa (2026-12-24)

- **Qué se probó:** el .rbf de la semilla 2 de de30cb1 (CPU −0,184 ns, sistema −0,005 ns: no cumplía por poco), en el
  MiSTer del dueño, salida SCART RGB a un CRT de 15 kHz, con su BIOS y su flash (`boot0.rom`, `boot1.rom`). Un video de
  cámara contra la pantalla y un fotograma del menú están en `dreamcast-fpga/placa-2026-12-24/` (fuera de git).
- **Qué funcionó:** carga de boot0.rom, logo, pantalla "Set Date/Time" con 11/27/1998 00:00 (la hora de su flash), el
  mando, la confirmación (la BIOS escribe la flash y arranca de nuevo), el menú con cuatro iconos y "Please insert game
  disc". El audio no se pudo oír en el video.
- **Error del reloj:** el dueño confirmó 11/27/1998 00:00 y el menú mostró 12/24/2026 09:53, con MiSTer en 2026-12-24
  00:35. Es la mitad alta de la hora de MiSTer con la mitad baja de la fecha puesta (2026-12-24 00:35:50 con los 16 bits
  bajos de 1998-11-27 00:00 da 2026-12-24 09:53:04). En `aica_top.sv` cualquiera de las dos escrituras (+0 la mitad
  alta, +4 la baja) borraba el permiso (`rtc_en`), y la BIOS da el permiso una vez y escribe la baja y después la alta,
  así que la alta se perdía. En Flycast (`core/hw/aica/aica_if.cpp`, `writeRtcReg`) solo la escritura de la mitad alta
  borra el permiso. Arreglado así (commit siguiente a 60de64f). El simulador escribe cada escritura del reloj en su
  registro (`aica_rtc: escritura ...`). Probado en el simulador con la flash original y el reloj en 2026-12-24 00:35: al
  confirmar 11/27/1998 00:00 la BIOS escribe `+8 = 0001` (permiso), `+4 = 8900` (la mitad baja) y `+0 = 5bfc` (la
  alta); con el arreglo entran las dos (el reloj queda en 0x5BFC8900) y, tras el reinicio de la BIOS, el menú muestra
  11/27/1998 00:00 (campo 1100, `capturas/bios_menu_fecha_puesta_campo1100.png`). La flash que escribe es idéntica byte a
  byte a la de la prueba anterior, y el segundo arranque con esa flash va directo al menú (los 50 cuadros iguales a los
  de antes).
- **La fecha en la placa, de ahora en adelante:** MiSTer pone su hora en el reloj del AICA cada vez que carga el core,
  y la BIOS compara esa hora con la que guardó en la flash. Si en la pantalla de fecha se deja 11/27/1998, la flash queda
  con 1998 y la BIOS la vuelve a pedir en cada arranque (MiSTer da 2026). Con la fecha de hoy puesta una vez, los
  arranques siguientes van directo al menú (acepta hasta 10 días de diferencia), como una consola con su pila.
- **OSD bloqueado:** al cambiar "Date from MiSTer in flash" con la BIOS en el menú, el OSD se quedó bloqueado para
  siempre, y el nombre salía cortado ("Date from MiSTer in fla:Off"). `dc_flash_time.sv` tomaba la opción en caliente:
  al encenderla, con la flash ya cargada y la hora puesta, escribía sus seis bytes por el cargador con la máquina en
  marcha. `aw_sys.sv` solo atiende el puerto del cargador en reset (`m_we[12] = ... rst ? ld_we : vclr_on`), y la espera
  del cargador (`ld_wait = ld_we`) es la de `hps_io`, por donde pasa también el OSD. Arreglo: la opción se toma al
  cargar la flash (`en_q`, cambiarla después no hace nada hasta la próxima carga del core), el cargador acepta esos
  bytes solo con la máquina retenida (`ft_ack` con `hold`), y la opción se llama **"MiSTer time to flash"**. Prueba
  nueva en `run_flash_time.sh` (caso 3: la opción encendida después de la carga no escribe nada ni retiene la máquina).
  En el simulador de la máquina completa no se ve (no lleva `Dreamcast.sv` ni `hps_io`).
- **Sin animación ni música de arranque:** el logo sale completo de una vez y no suena la música; los sonidos del menú
  (moverse, elegir, volver) suenan bien, así que el AICA y su ARM funcionan. En el simulador se ve igual: negro hasta el
  campo 140 y el logo entero en el 150, sin el remolino de antes. La BIOS del dueño es buena: su `dc_boot.bin` (CRC32
  89f2b1a1, SHA1 8951d1bb219ab2ff8583033d2119c899cc81f18c) es igual al `mpr-21931.ic501` que lista MAME
  (`src/mame/sega/dccons.cpp`). La flash es de cada consola y no tiene huella de referencia; sus cabeceras KATANA_FLASH
  están y 0x1A000 dice "00111Dreamcast". Causa y arreglo: ver "Animación y música de arranque" abajo.

## Segunda prueba en placa (2026-12-24)

- **Qué se probó:** el .rbf de la semilla 4 de 8bf4eea (la primera que cumple todos los tiempos), en el mismo MiSTer y
  CRT. Es la versión sin la animación de arranque (c9e4e47 vino después).
- **Lo que dijo el dueño (14:54 UTC):** "El OSD ya no se bloquea, pongo la fecha manualmente y ya deja de pedirla al
  reiniciar, el resto sigue igual". Queda probado en la placa: el arreglo del OSD ("MiSTer time to flash" tomada al
  cargar), el del reloj del AICA (la fecha puesta entra entera) y la flash guardada en la SD (boot1.vhd conserva la fecha
  entre arranques). No dijo si el menú muestra bien la hora; "el resto sigue igual" es lo de la primera prueba (logo sin
  animación ni música, sonidos del menú bien, el icono del mando algo raro).
- **Por probar en la placa:** la animación y la música de arranque (c9e4e47) y el lector de discos (fase 2), en la
  próxima compilación.

## Animación y música de arranque (2026-12-24, rama claude/arranque)

- **La referencia:** Flycast como biblioteca (`sim/flycast/fcref`, ahora con `--content -`: sin disco) con la BIOS y la
  flash del dueño: negro hasta el cuadro 50, fondo gris desde el 60, la bola roja que rebota, las letras de "Dreamcast",
  la espiral y el fundido; la música suena de 1,0 s a 8,5 s.
- **La causa:** se compararon los accesos a los registros de Flycast (una traza local en `sb_mem.cpp`, no subida) con
  `dcsim --trace-regs`. Después de soltar el reset del ARM la BIOS lee el estado alterno del GD-ROM (0x5F7018): en
  Flycast es 0x00 y el estado del lector (0x5F708C) 0 = ocupado, porque Flycast arranca el lector "ocupado" un segundo
  (`imgread/common.cpp`, `initDrive` sin disco: sentido 2/04/01, y al segundo `discSwapCallback`: sentido 6/29/00 y "sin
  disco"). La BIOS entonces hace su SET FEATURES (EF), toca la animación y la música mientras el lector gira, y solo
  hacia los 8,8 s manda el paquete A0 y ve 7 (sin disco). `dc_gdrom.sv` respondía DRDY (0x40) y "sin disco" (7) desde el
  reset: la BIOS saltaba la introducción entera.
- **El arreglo (`dc_gdrom.sv`):** tras el reset el lector está ocupado `BUSY_CLKS` relojes (81 000 000: un segundo a
  81 MHz, como un lector real que arranca): estado 0x00, estado del lector 0, sentido 2/0x04; después "sin disco" (7) con
  sentido 6/0x29 (encendido). `tb_gdrom.sv` prueba ese arranque (con `BUSY_CLKS` 400): estado 0x00, estado del lector 0,
  EF con CHECK (0x41) y sentido 2, después 7 y REQ_ERROR 6/0x29, y el resto como antes.
- **Resultado en el simulador:** la animación completa, igual a la de Flycast: gris desde el campo 150, la bola, las
  letras (campo 300), la espiral (450), el fundido (600) y negro en el 640 (`capturas/arranque_animacion_*.png`). Con la
  flash original (pide la fecha) la animación va igual y la pantalla de fecha sale en el campo 700. El arranque tarda
  más en el core que en Flycast (la CPU va a 73,6 MHz y no a 200), así que la BIOS llega al lector a los 0,65 s: dentro
  del segundo ocupado.
- **La música, en el simulador:** sonaba saturada y a saltos (el mismo valor 13 a 80 muestras seguidas). La traza de
  las escrituras a los registros del AICA (`+define+AW_SNDRATE`, abajo) es igual a la de Flycast (traza local en
  `aica_mem.cpp`); la música es un flujo ADPCM largo (formato 3) en las voces 48 y 49 (0x32040 y 0x34060, LEA 0x4000,
  bucle, tono 1), y los datos del anillo en la RAM de sonido son ADPCM sano en los dos. Con un banco pequeño
  (`aica_voices` con las mismas escrituras y la RAM volcada) la voz avanzaba 2048 posiciones por muestra: en
  `aica_vstep.sv` `n` se asignaba bloqueante en T_RATE y no bloqueante en T_STEP, y Verilator 5.020 con
  `-Wno-BLKANDNBLK` la dejaba en 0, así que el primer paso la volvía 2047. Era solo del simulador (Quartus asigna bien):
  ahora es no bloqueante en los dos sitios, el banco da tono 1 y los valores del decodificador aparte, y
  `tb_vstep.cpp` (200 000 voces de todos los formatos contra el modelo de Flycast) da 0 diferencias. Ya no queda ninguna
  asignación mixta en el core: el simulador se compila sin `VWAIVE`. (Los arranques medidos antes con el simulador
  tenían el sonido mal por esto; la imagen no.)
- **Ayudas del simulador nuevas (`+define+AW_SNDRATE`, solo simulación):** `snd_rate` cada 0,1 s (muestras, pasadas de
  voces, accesos y espera del ARM; `aw_sys.sv`) y `aica_w`, cada escritura a los registros de canal y comunes
  (`aica_top.sv`), en el formato de la traza local de Flycast. Se usan con
  `BDIR=... VWAIVE="+define+AW_SNDRATE" ./build.sh`.
- **Hasta el menú (2026-12-24, flash del dueño con la fecha de hoy):** el logo completo hacia el campo 710, se desvanece
  (750), gris (780-790), negro del 800 al 890 mientras la BIOS arma el menú (el SH-4 trabaja: miles de accesos al PVR
  por campo) y el menú en el campo 900 (`capturas/arranque_menu_tras_animacion_campo900.png`). En Flycast el menú sale
  en el cuadro 720, sin el negro largo: la CPU del core es más lenta. La música del simulador empieza a los 2,40 s y su
  forma coincide con la de Flycast (correlación 0,999 en 20 156 muestras). Falta oírla y verla en la placa.
- **Idioma:** el menú ya sale en español ("Música", "Configuración"), guardado por la BIOS en la flash. Falta ver que
  siga así tras apagar y encender.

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

Antes de pedir una compilación (desde 2026-12-24): la profundidad lógica de los módulos cambiados, con Yosys, en
Linux, unos segundos por módulo:

```
python3 -m pip install yowasp-yosys     # una vez
tools/timing/profundidad/profundidad.sh dc_gdrom 10 rtl/dc_gdrom.sv rtl/bram_be.sv
tools/timing/profundidad/profundidad.sh holly_maple 10 rtl/aw_pkg.sv rtl/holly_maple.sv
```

Da los registros más profundos (niveles de LUT de 6) y el camino más largo. Comparar con el mismo módulo de una
versión que cumplía (`git show 8bf4eea:rtl/... > /tmp/...`). Como referencia, 16 niveles dieron +0,082 ns en Quartus
(8bf4eea, semilla 4) y 28 dieron unos −7,7 ns; un módulo nuevo debería quedar en 12 o menos.

## Cómo probar el .rbf en un MiSTer

Para la fase 2 (el lector de discos, el programa MiSTer nuevo y el disco de prueba): `docs/instalar.md`, con los pasos
uno por uno y cómo volver atrás.

1. MiSTer DE10-Nano **con módulo de SDRAM** (la RAM de sonido vive ahí). Salida de video directa (DV1) o analógica a un
   CRT de 15 kHz; no hay escalador HDMI.
2. Copiar `Dreamcast.rbf` a `_Console` (o donde se carguen los cores) de la SD.
3. En `games/Dreamcast/` de la SD: `boot0.rom` = el volcado propio de la BIOS (`dc_boot.bin`, 2 MB) y `boot1.rom` = el de
   la flash (`dc_flash.bin`, 128 KB).
4. Modo fiel (por defecto): además una copia de la flash como `games/Dreamcast/boot1.vhd`. El core la carga en lugar de
   boot1.rom y guarda ahí lo que la BIOS escriba (la fecha, el idioma, los ajustes). Sin ese archivo nada se guarda.
5. OSD: "Video cable" (RGB por defecto), "CPU clock" en su página (73,6 MHz por
   defecto), "Reset".
6. Sin disco, lo esperado es el logo, la pantalla de fecha y hora la primera vez, y el menú principal.

## Pruebas del repositorio

- `sim/sh4/run_fdiv.sh [paso]`: la división y las raíces de `sh4_fdiv.sv` contra la unidad anterior y contra el PC, en
  los dos redondeos (unos 3 minutos; con paso 16, 15 segundos), y la tabla contra la de `tools/sh4_fdiv/mktab.py`.
- `sim/sh4/run_fdivcpu.sh [-n programas]`: la CPU entera con la división nueva contra ella misma con la anterior,
  programas al azar de la FPU con interrupciones.
- `sim/dc/lint.sh`: revisión de todo el core con Verilator.
- `sim/dc/run_rtc.sh`: la conversión de la hora de MiSTer (`dc_rtc.sv`).
- `sim/dc/run_flash_time.sh <flash>`: la antigua opción del OSD que ponía la hora en la flash (`dc_flash_time.sv`, fuera
  de la compilación desde la v0.3).
- `sim/dc/run_flash_sd.sh <flash>`: la flash en la SD (`dc_flash_sd.sv`): montaje, guardado tras la pausa, al abrir el
  OSD, escrituras durante un guardado, imagen de solo lectura.
- `sim/dc/run_gdrom.sh`: el GD-ROM sin disco y con disco (TOC, 0x71, PIO, DMA, audio de CD; rama `claude/fase2`).
- `sim/aica/run_exts.sh`: el audio de CD en la mezcla del AICA (rama `claude/fase2`).
- `hps/dc_disc_test.cpp`: compara dos imágenes de disco (GDI y CHD) sector por sector (rama `claude/fase2`).
- `sim/sh4/run_hs3tb.sh`: las 122 pruebas de la CPU (con Verilator 5.020 hace falta cambiar `<=` por `=` en la línea 223
  de `sim/sh4/hs3/cpu_core_tb.sv`, solo en una copia).
- `sim/dc/dcsim`: la máquina completa (ver `sim/dc/README.md`). Opciones usadas aquí: `--bios`, `--flash`, `--cable rgb`,
  `--rtc s` (la hora de MiSTer, segundos desde 1950), `--flash-time` (lo que hacía la opción del OSD quitada en la v0.3), `--maple guion` (el mando),
  `--reset-at n` (el reset del OSD), `--save-at n` / `--restore` (estados), `--dump n flash`, `+vmusd=archivo` (el VMU
  del mando A desde la SD por `dc_vmu_sd.sv`, y lo que guarda en `archivo.out`).
- `tools/flash/dc_flash_time.py`: lista los bloques de configuración de una flash y pone una hora en el último.

## Pendiente

- Compilar y medir el gemelo del error de dirección (semillas 1-4 y `rutas.tcl`); si queda poco, probar más semillas (5 a 8); si no, la ruta `mawb.valid` → `agu_base_q`.
- Probar en la placa el reloj corregido: poner la fecha de hoy y ver la misma en el menú; apagar y encender y ver que va
  directo al menú; ver que el idioma sigue en español.
- Probar en la placa la animación y la música de arranque (rama claude/arranque, aún no compilada en Quartus).
- Secundario, por pedido del dueño ("primero a lograr que todo nos funcione"): el icono del control en el menú se ve
  raro en la placa (lavado y translúcido en el video, que es de cámara contra el CRT); en el simulador el VMU del menú
  sale con líneas de peine (`capturas/bios_menu_iconos_campo490.png`). Ver también si el óvalo verde junto a "Select" y
  en "Please insert game disc" lleva una letra en la consola (en la placa y en el simulador sale liso): comparar con
  Flycast.
- Franja oscura bajo el logo.
- FPU de doble precisión del SH-4; desvío de color frente a Flycast.
- Fase 2 (GD-ROM y lectura de discos en Main_MiSTer), fase 3 (VMU), fase 4.
- Probar el disco de prueba (GDI) cuando el GD-ROM lea discos.

## Archivos fuera de git

Todos en la carpeta del proyecto `dreamcast-fpga/` (fuera del repositorio; **nunca se suben a git**):

- `bios/`: el volcado de la BIOS y de la flash del dueño (`dc_boot.bin.gz`, `dc_flash.bin`).
- `discos/`: un disco de prueba (GDI en zip, homebrew) para la fase 2.
- `capturas/`: las capturas del simulador de la tabla de arriba.
- `quartus-2026-12-22/`: los informes de Quartus del dueño (y `semilla4/`); `quartus-2026-12-23/`: las semillas de da20a06 y `semilla4/` con sus seis informes de rutas; `quartus-2026-12-23b/`: las semillas de 4bbe6af (el `semillas.txt` trae las tres pasadas seguidas) y los ocho informes de su semilla 4; `quartus-2026-12-24/`: lo mismo para de30cb1 (cuarto bloque de `semillas.txt`); `quartus-2026-12-24b/`: 8bf4eea (quinto bloque, y siete informes de su semilla 4).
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
| de30cb1, 60de64f | Tiempos: la decodificación del FPSCR llevada con cada etapa |
| 8bf4eea | Tiempos: el error de dirección con un gemelo de los bits bajos del AGU; el reloj del AICA; la opción de la fecha solo al cargar; la primera prueba en placa |
| cf3979d | Arranque: el GD-ROM ocupado un segundo tras el reset (animación y música de la BIOS); `n` no bloqueante en aica_vstep (sonido del simulador) |

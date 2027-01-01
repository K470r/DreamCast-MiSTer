# Qué se puede recortar de lo heredado (revisión del 2026-12-30)

Pregunta del dueño (2026-12-29): qué se puede recortar de lo que viene de NAOMI, de Atomiswave y del SH-4 de
ika-musume (HS3) para ganar espacio, "siempre y cuando siga siendo una Dreamcast hecha y derecha". Revisión de solo
lectura: no cambia ninguna rama de código.

Los números son ALM del ajuste de Quartus de 036fe39, semilla 4 (la versión que cupo, 40.411 ALM, el 96 %;
`dreamcast-fpga/quartus-2026-12-25-recorte/Dreamcast.fit.rpt.gz`, "Fitter Resource Utilization by Entity"): son
medidos, salvo donde dice "estimado". El límite que aprieta es el de los LAB (4.181 de 4.191 en esa semilla) y los
bloques M10K están casi llenos (533 de 553).

## Lo que ya no está

Lo que solo usaban la NAOMI o el Atomiswave ya queda fuera del Dreamcast: el cartucho y su descifrado, el MIE y el
JVS, los registros de E/S del Atomiswave, el número de serie de la placa y la versión de CPU que lee la BIOS de la
NAOMI (`ifdef NAOMI`), la superposición de diagnóstico y su interruptor (quitados el 2026-11-29), el registro de
depuración (`AW_DBGLOG`, no se compila), el HDMI y el escalador del marco de MiSTer (`MISTER_DEBUG_NOHDMI` y las demás
opciones de `Dreamcast.qsf`) y la medida de video del menú de MiSTer (`MISTER_NO_VIDEO_CALC`, en 036fe39). Los anchos
de dirección ya son los del Dreamcast (8 MB de video, 16 MB de RAM principal), y el maestro de DDR3 del AICA está
quieto porque su RAM va en la SDRAM.

## Módulo por módulo

| Módulo | ALM | De dónde viene | ¿Lo usa una Dreamcast? |
|---|---|---|---|
| `sh4_cpu` (la CPU entera) | 13.025 | HS3 de ika-musume, llevado a SH-4 en el core de Atomiswave | sí |
| `int_pipe` (el cauce) | 9.861 | HS3 | sí; lleva copias de caminos para llegar a 73,6 MHz ("rails") |
| `sh4_fpu` (FPU) | 2.463 | port SH-4 del Atomiswave | sí |
| `sh4_fvec` (FIPR, FTRV) | 1.321 | port SH-4 del Atomiswave | sí: la transformación de vértices de los juegos 3D |
| `sh4_fpu:u_fdiv` (división y raíz) | 580 | port SH-4 del Atomiswave | sí (FDIV, FSQRT); aparte para no frenar la FPU. En la rama `claude/fdiv-dsp` (sin compilar) la reemplaza `sh4_fdiv`, más pequeña (ver ESTADO) |
| `mac_dsp` (MUL, MAC) | 513 | HS3 | sí |
| `sh4_fpr` (registros de la FPU) | 502 | port SH-4 del Atomiswave | sí |
| `bp_mlab` (predicción de saltos) | 341 | port SH-4 del Atomiswave | el chip no la tiene: acelera la CPU |
| `sh4_cache` (cachés, colas de escritura, UTLB) | 2.176 | port SH-4 del Atomiswave, sobre la de HS3 | sí; la caché de instrucciones es de 32 KB (el chip 8 KB), en M10K |
| `sh4_periph` (TMU, INTC, DMAC 2, BSC, SCIF) | 702 | port SH-4 del Atomiswave | sí; ya solo lo que usan los juegos |
| `sh4_l2` (caché de segundo nivel) | 490 + 140 M10K | NAOMI | el chip no la tiene: acelera la CPU |
| `holly_pvr` (PowerVR2) | 14.513 | Atomiswave | sí |
| `aw2d_lb` (constructor de listas del TA) | 6.094 | Atomiswave | sí; con dos divisores de 252 ALM cada uno, lado a lado |
| `aw2d_core` (núcleo de mosaicos) | 6.196 | Atomiswave | sí |
| `aw2d_tex` (texturizador, dentro de `aw2d_core`) | 2.442 | Atomiswave | sí; el Fitter le suma unas 2.000 ALUT (ver ESTADO) |
| `vram_snap` | 119 + 8 M10K | Atomiswave | sí: los juegos escriben texturas justo después de STARTRENDER |
| `bg_bias`, `ta_fifo`, `aw2d_scanout`, `aw2d_wcomb` | 167, 180, 169, 109 | Atomiswave | sí |
| `aica_top` (sonido) | 5.252 | Atomiswave | sí |
| `aica_voices` (64 voces) | 3.121 | Atomiswave | sí |
| `aica_arm` (ARM7 del sonido) | 1.212 | Atomiswave | sí: el programa de sonido de cada juego corre ahí |
| `dc_gdrom` (lector) | 1.158 | de este proyecto | sí; incluye el audio de CD |
| `aw2d_ddrarb` (árbitro de DDR3) | 799 | gaelco3d (del dueño) | sí |
| `aw_bus` | 666 | Atomiswave | sí |
| `holly_ch2` (DMA del canal 2 y YUV) | 398 | Atomiswave y NAOMI | sí |
| `aica_sdram` (RAM de sonido en SDRAM) | 314 | Atomiswave | sí |
| `cpu_bridge` | 299 | Atomiswave | sí |
| `holly_sb`, `holly_maple`, `holly_g2dma`, `fsca_unit` | 252, 189, 175, 162 | Atomiswave | sí |
| `dc_flash_sd`, `dc_flash_time`, `aw_nvram` | 171, 106, 131 | de este proyecto / Atomiswave | la flash en la SD; `dc_flash_time` es la opción del OSD "MiSTer time to flash" |
| marco de MiSTer (`osd`, `audio_out`, `hps_io`, `vga_out`, `sysmem`) | 471, 338, 219, 117, 101 | MiSTer | sí |

Conclusión: lo que queda es casi todo hardware propio de la Dreamcast (SH-4, el TA y el renderizador del PowerVR2,
el AICA con su ARM, los DMA de Holly, el GD-ROM, el Maple). Lo heredado que la consola no tiene son tres piezas que
aceleran la CPU (la caché L2, la predicción de saltos y la caché de instrucciones de 32 KB) y copias de lógica para
cumplir los tiempos. Faltan además piezas de una Dreamcast completa que pedirán espacio más adelante: el DSP del AICA
(los efectos de reverberación), los volúmenes modificadores (sombras), la MMU y la doble precisión de la FPU.

## Lo que no quita nada

| Candidato | Ahorro | Efecto | Riesgo |
|---|---|---|---|
| Que el Fitter no infle el texturizador (`aw2d_tex`: retiming, lógica y optimización apagados por instancia, la variante tex-d, ya en `claude/v0.2`) | hasta unos 1.000 ALM (estimado: las 2.084 ALUT que el Fitter le sumó en area2) | ninguno en la consola | el reloj del sistema: sus rutas tenían +0,5 ns; se ve en la primera semilla |
| Las tablas de respuesta del lector (el texto 0x71 de seguridad y los nombres) en una ROM | Yosys: 82 LUT (3.223 a 3.141), unos 40 ALM | ninguno | bajo, pero no vale el cambio: usa un M10K de los 20 libres |
| Memorias en LAB (MLAB, como la tabla de saltos) a M10K | unos 10 ALM por memoria (ver ESTADO, "Opciones para que quepa") | ninguno | casi todas se leen sin registro y no pueden pasar |

No encontré otro trozo grande sin uso: lo que solo servía a la NAOMI o al Atomiswave ya está fuera, y lo que queda
de cada módulo lo usa la consola.

## Lo que cuesta algo (lo decide el dueño)

Ordenado de menos a más pérdida para el juego:

| Candidato | Ahorro | Lo que se pierde |
|---|---|---|
| **Hecho el 2026-12-30 (rama `claude/v0.3`, lo pidió el dueño):** la opción del OSD "MiSTer time to flash" (`dc_flash_time`, apagada por defecto) | 106 ALM | el atajo de poner la hora de MiSTer en la flash; la fecha sigue entrando por la BIOS y se guarda en `boot1.vhd` |
| Un solo divisor en el constructor de listas (`aw2d_lb_div`, hoy dos lado a lado) | unos 250 ALM (estimado: uno de los dos) | la preparación de cada triángulo con planos tarda unos 13 relojes más; con escenas de muchos triángulos, menos velocidad |
| El audio de CD (CDDA) | 500 a 800 ALUT, 4 M10K, 2 a 4 DSP (estimado) | la música de las pistas de audio, que usan muchos juegos |
| La predicción de saltos | unos 340 ALM de MLAB más su lógica (estimado) | velocidad de la CPU en todos los juegos |
| La caché L2 | 490 ALM y 140 M10K | velocidad: la CPU espera más a la DDR3 |
| El divisor aparte de la FPU | 580 ALM | velocidad en los juegos 3D (la división detendría la FPU 17 relojes) |
| FIPR y FTRV en varias pasadas (`sh4_fvec`) | 600 a 800 ALM (estimado, de 1.321) | velocidad en los juegos 3D: transforman cada vértice así |

Las cuatro últimas frenan la CPU, y los juegos ya van lentos (`docs/compatibilidad.md`).

## Recomendación

No quitar nada de la consola por ahora. Primero ver cuánto ocupa `claude/v0.2` (el arreglo de "Juego", la licencia y
el VMU, con la variante tex-d del texturizador) en la primera semilla. Si no cabe, lo que menos se nota es la opción
"MiSTer time to flash" (106 ALM); lo siguiente ya cuesta velocidad o música. Para ganar espacio de verdad sin perder
nada, la palanca es el Fitter (tex-d), no el RTL heredado.

**Lo que pasó (2026-12-30):** la v0.2 cupo (41.080 ALM, 98 %, un LAB libre), pero tex-d ahorró 420 ALM, no los ~1.000
estimados, y le costó al texturizador −1,683 ns en el reloj del sistema: sin la síntesis física, el Fitter ya no partía
la cuenta de la fila (`sv0`/`sv1`: el ajuste de la coordenada y la multiplicación por el paso en un solo reloj). La
v0.3 (`claude/v0.3`) le da a esa multiplicación un reloj propio (`aw2d_tex.sv`, etapa F0b) y quita "MiSTer time to
flash", que el dueño eligió quitar (`docs/ESTADO.md`, "La v0.3").

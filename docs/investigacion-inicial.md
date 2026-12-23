# Core Dreamcast para MiSTer: investigación inicial (2026-12-18)

Notas de la investigación previa a crear este repositorio (copiadas tal cual de las notas del proyecto, sin cambios de
fondo). Resumen propio de lo leído en cada repositorio; en ese momento aún no existía este repositorio.

## Repos que dio el dueño (verificados, existen)

### decoryah/Arcade-Atomiswave_MiSTer  (GPL-3.0, commits 2026-12-10 a 12-13)
- Core real 100% FPGA del Atomiswave (Dreamcast en placa arcade). 18 juegos funcionan, 10 preliminares.
- SH-4 basado en HS3 (SH-3 de ika-musume, BSD-2) + FPU iterativa propia (sh4_fpu.sv), caché SH-4, store queues,
  UTLB solo para mapear store queues (no MMU completa). Reloj 73,6 MHz, overclock hasta 115,7 MHz (real: 200 MHz).
- PowerVR2: renderizador "lean" propio (aw2d_*), no el chip completo. Holly: SB, CH2 DMA (TA), G2 DMA, Maple directo
  (holly_maple.sv, controles tipo Dreamcast + pistola, portado del comportamiento de Flycast).
- AICA: ARM7 + 64 voces, sin DSP (sin reverb/eco). RAM de sonido 2 MB en SDRAM (módulo obligatorio).
- Memorias en DDR3. Solo salida 15 kHz (DV1/CRT, 480i/240p), sin escalador HDMI (no cabe).
- Recursos (fit 20261206): 38.805/41.910 ALM (93 %), 479/553 bloques RAM (87 %), 79/112 DSP.
- docs/architecture.md: estudio de recursos muy útil (HS3, polly2-rtl, Model 2) y mención de DreamSTer.

### decoryah/Arcade-Naomi_MiSTer  (GPL-3.0, commits 2026-12-06 y 12-14)
- Evolución del de Atomiswave: mismo SH-4, renderizador, AICA y DDR3. Añade cartuchos M2 + 315-5881, MIE, JVS, EEPROM.
- 24 cartuchos + 62 juegos por imágenes netboot (incluye juegos GD-ROM y el port de Ikaruga de Dreamcast).
  Juegos 3D funcionan (DOA2, Power Stone, Virtua Tennis) con ralentizaciones en escenas pesadas.
- Límites: sin modifier volumes (sombras), sin mipmaps, translúcidos ordenados por tile, sin texturas YUV
  (vídeos Sofdec salen mal), sin unidad GD-ROM ni DIMM, sin HDMI.
- Recursos (fit 20261214): 40.538/41.910 ALM (97 %), 541/553 bloques RAM (98 %), 87/112 DSP.

### Qué cubren ya del hardware de Dreamcast
SH-4 (parcial: sin MMU completa, más lento), Holly (SB, DMA CH2/G1/G2, Maple, interrupciones), PowerVR2 reducido,
AICA (sin DSP), RTC del AICA, memorias en DDR3/SDRAM. Dreamcast tiene menos RAM que Naomi (16 MB main, 8 MB VRAM,
2 MB sonido frente a 32/16/8).
Falta para Dreamcast: unidad GD-ROM (registros ATA/paquetes en G1, PIO/DMA, TOC, audio CD-DA al AICA), flash de
128 KB y su guardado, mapa de memoria y BIOS de Dreamcast, Maple con mando + VMU (guardado en SD) + vibración,
cable de vídeo/región, y en el lado ARM un módulo de Main_MiSTer que lea GDI/CHD/CDI y entregue sectores.

## Repos adicionales (verificados con git ls-remote)
Imprescindibles:
- MiSTer-devel/Template_MiSTer (GPL-2.0): base sys/ del framework, para sincronizar.
- MiSTer-devel/Main_MiSTer (GPL-3.0): binario ARM; no tiene soporte Dreamcast; hay que añadir support/dreamcast
  tomando como modelo support/saturn, psx, megacd y chd.
- ika-musume/HS3 (BSD-2): CPU base del SH-4 de decoryah.
- flyinghead/flycast (GPL-2.0): emulador de referencia para comparar trazas (no copiar código al core GPL-3).
- mamedev/mame (GPL-2+, powervr2.cpp y dc.cpp BSD-3): referencia de hardware y del renderizador.
Muy recomendados:
- MiSTer-devel/Saturn_MiSTer y MiSTer-devel/PSX_MiSTer (GPL-2.0 PSX; Saturn sin LICENSE en raíz): referencia de CD por HPS y DDR3.
- skmp/dreamcast-tests: pruebas de hardware real del PVR/TA comparando con emulador.
- skmp/nulldc3 (licencia propia + GPL/LGPL): emulador de desarrollo con depurador y refsw3 (renderizador de referencia).
- KallistiOS/KallistiOS (BSD/KOS): homebrew de prueba.
- ArtemioUrbina/240pTestSuite (GPL-2.0): pruebas de vídeo para Dreamcast.
Solo referencia (SIN licencia, no se puede copiar código sin permiso del autor):
- skmp/polly2-rtl: PowerVR2 en SystemVerilog, exacto; 36k ALM, no cabe junto a CPU y sonido.
- skmp/shrike4-rtl: SH7091 (SH-4 de Dreamcast) completo con MMU, exacto al ciclo; tamaño en FPGA desconocido.
- skmp/DreamSTer y skmp/minicast: híbrido (SH-4 emulado en el ARM + polly2 en FPGA), 15-60 fps, no es core MiSTer.
Opcionales: inolen/redream (GPL-3, sin cambios desde 2018), skmp/reicast-emulator, alphanu1/sega-model2-mister (GPL-3).
Documentación: manual SH7750/SH7091 de Renesas, docs de Marcus Comstedt (mc.pp.se/dc), dreamcast.wiki, segaretro (no verificados hoy).

## Riesgos
1. Espacio: Naomi ya usa 97 % ALM y 98 % bloques RAM; quitar cartucho/MIE/JVS libera algo, GD-ROM y VMU lo gastan.
2. CPU a 73,6-115,7 MHz frente a 200 MHz: juegos 3D pesados irán lentos (la mayoría del catálogo de Dreamcast).
3. Renderizador: faltan modifier volumes, mipmaps, orden por píxel, YUV (Sofdec, muy usado en Dreamcast).
4. MMU completa: juegos Windows CE la necesitan; el SH-4 actual solo mapea store queues.
5. GD-ROM: trabajo doble, RTL + Main_MiSTer (fork del binario ARM o PR upstream).
6. Sin HDMI: solo 15 kHz; Dreamcast suele usarse por VGA/HDMI.
7. Cierre de tiempos: compilaciones de 2+ horas y barridos de semillas.
8. Licencias: el repo nuevo será GPL-3 por derivar de decoryah.

## Propuesta de repo (el dueño la aprobó el 2026-12-18)
Nombre sugerido Dreamcast_MiSTer, privado al inicio, GPL-3. Base: árbol de Naomi; quitar naomi_cart, m2crypt, naomi_mie,
naomi_maple, x76f100; traer holly_maple.sv de Atomiswave; nuevos gdrom.sv, dc_flash, mapa de memoria DC; carpeta
main/ o fork de Main_MiSTer con support/dreamcast; sim/ con Verilator y homebrew KOS; docs/ con créditos (decoryah, HS3).
Fases: 1) BIOS arranca al logo sin disco; 2) Maple + VMU, menú de BIOS; 3) GD-ROM y homebrew GDI/CDI;
4) juegos 2D comerciales; 5) YUV, modifier volumes, HDMI si cabe.
Sin BIOS ni ROMs en el repo: dc_boot.bin y dc_flash.bin los pone el usuario en games/Dreamcast.

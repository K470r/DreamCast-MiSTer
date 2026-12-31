# Sega Dreamcast para MiSTer

> **En desarrollo, se aceptan manos.** Este core arranca la BIOS real de la Dreamcast y juegos comerciales desde
> discos GDI y CHD en un MiSTer (DE10-Nano). La versión publicada es la **v0.3** (2026-12-31, versión de prueba): trae
> el VMU con las partidas guardadas en la SD y el arranque desde el menú de la BIOS. Los juegos 3D todavía van más
> lentos que en la consola. Todo el trabajo, las decisiones y las pruebas están en [`docs/ESTADO.md`](docs/ESTADO.md).

**No hay BIOS, flash ni juegos en este repositorio, y no se van a agregar.** Cada quien usa su propio volcado de la
BIOS (`dc_boot.bin`, 2 MB) y de la flash (`dc_flash.bin`, 128 KB) y sus propios discos.

[English summary below.](#english-summary)

## Lo que funciona (probado en la placa)

- La BIOS: la animación de arranque con su música, la pantalla de fecha y hora, el menú, el mando estándar por Maple y
  los sonidos del menú. La fecha y los ajustes se guardan en la SD como en la consola (`boot1.vhd`).
- El lector de discos (GD-ROM): imágenes GDI y CHD leídas en el ARM del MiSTer (el programa MiSTer con el soporte de
  Dreamcast de `hps/main_mister/`) y servidas al core por DMA.
- **Desde la v0.3:** el disco se carga con "Load disc" en el OSD y se arranca con "Juego" (Play) en el menú de la BIOS,
  como en la consola, o con "Reset". El VMU del mando A guarda las partidas en la SD (`games/Dreamcast/boot2.vhd`), y
  siguen ahí al volver a cargar el core. La pantalla de licencia de SEGA sale con su color (comprobado en el
  simulador; en la placa no se anotó).
- Salida de video directa (DV1) o analógica a un CRT de 15 kHz (RGB por SCART probado).

**Juegos probados en la placa**, con la velocidad a ojo del dueño (no medida), con la CPU a 73,6 MHz:

| Juego | Arranca | Velocidad percibida |
|---|---|---|
| Yukawa Treasure Hunt (GDI) | sí, desde la v0.1 | |
| Power Stone | sí | cerca del 80 % |
| Marvel vs. Capcom 2 | sí | la demostración cerca del 90 %; la selección de personajes muy lenta |
| Crazy Taxi | sí; guarda en el VMU (v0.3) | el juego cerca del 50 %; los menús casi normales |
| Virtua Tennis | sí | el juego cerca del 60 %; con la CPU a 90 MHz algo mejor, a 115,7 se rompen los gráficos |

Más detalle en [`docs/compatibilidad.md`](docs/compatibilidad.md).

## Por qué va lento (medido en el simulador)

En el simulador de la máquina entera, con una versión que cuenta dónde se va el tiempo (rama `claude/medir`,
[`docs/medir.md`](https://github.com/K470r/DreamCast-MiSTer/blob/claude/medir/docs/medir.md)), la primera pelea de
Power Stone sale a 30 imágenes por segundo: una cada dos campos. Ni la CPU ni el renderizador terminan una imagen en
un campo (16,7 ms). La CPU trabaja unos 26 ms por imagen, y casi la mitad de ese tiempo espera a la memoria y a la FPU,
sobre todo en el bucle que transforma los vértices. El renderizador tarda unos 20 ms en dibujarla. Para llegar a 60
harían falta las dos cosas: una CPU un 55 % más rápida y un renderizador un 20 % más rápido.

El SH-4 de la consola va a 200 MHz y hace hasta dos instrucciones por reloj. El de este core va a 73,6 MHz (el OSD
deja subirlo a 90, 101 o 115,7 MHz, sin comprobar) y hace una o menos.

## Lo que falta o falla

- La velocidad de los juegos 3D (arriba).
- La FPGA va casi llena (96 % de los ALM) y los tiempos dependen de la semilla del Fitter: la v0.3 cumplió con la
  semilla 5 de 8. Para que cupiera se quitaron la medida de video del menú de MiSTer (`MISTER_NO_VIDEO_CALC`) y la
  opción "MiSTer time to flash".
- Sin escalador HDMI ni 31 kHz por ahora. El icono del mando se ve raro en el menú.
- El SH-4 no tiene FPU de doble precisión, y hay un desvío de color frente a Flycast. Juegos que necesiten video YUV,
  sombras o la MMU no van todavía.
- El VMU no muestra su pantalla. Discos CDI: pendientes, al final.

## Requisitos

- MiSTer (DE10-Nano) con **módulo de SDRAM** (cualquier tamaño): la RAM de sonido vive ahí.
- Tu BIOS, tu flash y tus discos en `games/Dreamcast/` de la SD (abajo, "Lo que pone cada usuario").
- El programa MiSTer con el soporte de Dreamcast (no está en el oficial). Viene en el release; `hps/main_mister/` dice
  cómo armarlo y cómo volver al oficial. **update_all (o downloader) vuelve a poner el programa oficial y quita el
  soporte de discos.**

## Lo que pone cada usuario (no viene en el release)

Nada de esto va en el release ni en el repositorio: la BIOS y la flash salen de **tu propia consola**, y los discos son tus propios volcados. Todo va en la carpeta `games/Dreamcast/` de la SD del MiSTer.

| Archivo en la SD | Qué es | Tamaño | ¿Hace falta? |
|---|---|---|---|
| `games/Dreamcast/boot0.rom` | la BIOS de tu consola (el volcado que suele llamarse `dc_boot.bin`, con otro nombre) | 2 MB (2.097.152 bytes) | sí: sin ella el core no arranca |
| `games/Dreamcast/boot1.rom` | la flash de tu consola (el volcado que suele llamarse `dc_flash.bin`, con otro nombre) | 128 KB (131.072 bytes) | sí: la BIOS la necesita |
| `games/Dreamcast/boot1.vhd` | otra copia de esa misma flash, con este nombre: el core guarda en ella la fecha, el idioma y los ajustes | 128 KB | no, pero sin ella no se guarda nada y la BIOS pide la fecha en cada arranque |

**Lo que viene en el release:** `boot2.vhd`, un VMU vacío y formateado (128 KB). Va en `games/Dreamcast/boot2.vhd` y solo la primera vez: después guarda tus partidas. Sin él, los juegos dicen que no hay VMU.

**Tus discos:** imágenes de GD-ROM en formato **GDI** (el `.gdi` con sus pistas `trackNN` en la misma carpeta) o **CHD**, en cualquier carpeta dentro de `games/Dreamcast/`, y se cargan con "Load disc" en el OSD. **No sirven todavía:** CDI, ni un CDI pasado a CHD.

## Instalar, compilar

- Instalar el release en el MiSTer y volver atrás: [`docs/release-v0.3.md`](docs/release-v0.3.md).
- Compilar: Quartus Prime Lite **17.0.2** (la versión del marco de MiSTer). Abrir `Dreamcast.qpf` y compilar, o probar
  varias semillas del Fitter con `tools\timing\semillas.bat` (Windows). El diseño está al límite: `docs/ESTADO.md`
  dice qué semilla cumplió en cada versión.
- El simulador de la máquina entera (Verilator, con la BIOS y discos propios, comparación con Flycast): `sim/dc/` y
  `sim/dc/README.md`.

## En qué se puede ayudar

- La velocidad: menos relojes por instrucción en el SH-4 (la FPU, la caché, la memoria) y un renderizador más rápido.
- Espacio en la FPGA: lógica que se pueda recortar sin quitar funciones (`docs/recortes.md`).
- Probar más juegos (GDI o CHD de GD-ROM) y contar qué pasa.
- FPU de doble precisión, video YUV, MMU, HDMI y 31 kHz, la pantalla del VMU, discos CDI.

Ver [`CONTRIBUTING.md`](CONTRIBUTING.md).

## De dónde sale y créditos

La NAOMI y la Atomiswave son placas de arcade derivadas de la Dreamcast: el mismo SH-4, el mismo PowerVR2 (Holly) y el
mismo chip de sonido AICA. Este core parte de los cores de **decoryah** para esas placas, que ya corren todo eso en la
FPGA del DE10-Nano:

- [Arcade-Naomi_MiSTer](https://github.com/decoryah/Arcade-Naomi_MiSTer) (GPL-3): la base de este repositorio, con su
  historial. Se quitaron el cartucho M2, el chip 315-5881, la MIE, el X76F100 y los MRA. Los primeros commits del
  historial traen archivos de ese repositorio que ya no están: los `.rbf` del core de NAOMI en `releases/` y las
  capturas de juegos de NAOMI en `docs/`.
- [Arcade-Atomiswave_MiSTer](https://github.com/decoryah/Arcade-Atomiswave_MiSTer) (GPL-3): el controlador Maple
  (`rtl/holly_maple.sv`) y el mapa de memoria con los tamaños de la Dreamcast.
- El SH-4 está construido sobre [HS3](https://github.com/ika-musume/HS3) de **ika-musume** (BSD-2, ver
  `rtl/sh4/LICENSE.HS3`).
- El marco de MiSTer (`sys/`) y [Main_MiSTer](https://github.com/MiSTer-devel/Main_MiSTer) son de **MiSTer-devel**.
- [Flycast](https://github.com/flyinghead/flycast) (GPL-2) se usa solo como referencia de comportamiento y en el
  simulador como biblioteca externa; no se copia su código.

Todo el mérito del SH-4, el renderizador, el AICA y el sistema de memoria DDR3 es de decoryah y de ika-musume. El
trabajo de Dreamcast de este repositorio se hizo con ayuda de Claude (Anthropic).

## Licencia

GPL-3.0, igual que los cores de los que parte (ver `LICENSE`). El SH-4 derivado de HS3 conserva su licencia BSD-2.

## English summary

A Sega Dreamcast core for MiSTer (DE10-Nano), work in progress, built on decoryah's NAOMI and Atomiswave cores (same
SH-4, PowerVR2 and AICA) and ika-musume's HS3 SH-4. The current release is **v0.3** (2026-12-31, test release): it
boots the real BIOS and commercial games from GDI and CHD disc images on real hardware. Discs are read by a patched
Main_MiSTer on the ARM side (`hps/main_mister/`, included in the release). New in v0.3: load the disc with "Load disc"
in the OSD and start it from the BIOS menu ("Play") or with "Reset"; pad A's VMU saves games to the SD card
(`games/Dreamcast/boot2.vhd`, a blank one is in the release); the SEGA license screen shows in colour (checked in
the simulator). Tested on
hardware: Yukawa Treasure Hunt, Power Stone, Marvel vs. Capcom 2, Crazy Taxi and Virtua Tennis boot and look right,
but 3D games run slower than on the console (by eye, 50 to 90 %). In the full-machine simulator, Power Stone's first
fight draws 30 pictures a second: the CPU needs about 26 ms per picture and the renderer about 20, both over one
field. Known gaps: speed, no HDMI scaler or 31 kHz, no double-precision FPU, YUV video or MMU, no VMU screen, no CDI.
Requirements: an SDRAM module and your own BIOS, flash and discs (table below). **update_all restores the official MiSTer binary and removes disc support.** Build with Quartus Prime
Lite 17.0.2. **No BIOS, flash or game files are or will be in this repository.** The detailed log (in Spanish) is
`docs/ESTADO.md`; install steps are in `docs/release-v0.3.md`; how to help is in `CONTRIBUTING.md`. License: GPL-3.0
(HS3-derived SH-4: BSD-2).

#### What each user provides (not in the release)

None of this is in the release or the repository: the BIOS and the flash come from **your own console**, and the discs are your own dumps. Everything goes in the `games/Dreamcast/` folder of the MiSTer's SD card.

| File on the SD card | What it is | Size | Needed? |
|---|---|---|---|
| `games/Dreamcast/boot0.rom` | your console's BIOS (the dump often called `dc_boot.bin`, renamed) | 2 MB (2,097,152 bytes) | yes: the core does not start without it |
| `games/Dreamcast/boot1.rom` | your console's flash (the dump often called `dc_flash.bin`, renamed) | 128 KB (131,072 bytes) | yes: the BIOS needs it |
| `games/Dreamcast/boot1.vhd` | a second copy of that same flash, under this name: the core saves the date, language and settings in it | 128 KB | no, but without it nothing is saved and the BIOS asks for the date at every start |

**Included in the release:** `boot2.vhd`, a blank, formatted VMU (128 KB). It goes in `games/Dreamcast/boot2.vhd`, only the first time: after that it holds your saves. Without it, games say there is no VMU.

**Your discs:** GD-ROM images in **GDI** format (the `.gdi` with its `trackNN` files in the same folder) or **CHD**, in any folder under `games/Dreamcast/`, loaded with "Load disc" in the OSD. **Not supported yet:** CDI, or a CDI converted to CHD.

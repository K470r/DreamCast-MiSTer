# Sega Dreamcast para MiSTer

[Español](#sega-dreamcast-para-mister) · [English](#sega-dreamcast-for-mister)

> **En desarrollo, se aceptan manos.** Este core arranca la BIOS real de la Dreamcast y juegos comerciales desde
> discos GDI y CHD en un MiSTer (DE10-Nano). La versión publicada es la **v0.4** (2027-01-01, versión de prueba): la v0.3
> (el VMU con las partidas guardadas en la SD y el arranque desde el menú de la BIOS) con una raíz cuadrada más rápida
> en la CPU. Los juegos 3D todavía van más lentos que en la consola. Todo el trabajo, las decisiones y las pruebas están en [`docs/ESTADO.md`](docs/ESTADO.md).

**No hay BIOS, flash ni juegos en este repositorio, y no se van a agregar.** Cada quien usa su propio volcado de la
BIOS (`dc_boot.bin`, 2 MB) y de la flash (`dc_flash.bin`, 128 KB) y sus propios discos.

## Lo que funciona (probado en la placa)

- La BIOS: la animación de arranque con su música, la pantalla de fecha y hora, el menú, el mando estándar por Maple y
  los sonidos del menú. La fecha y los ajustes se guardan en la SD como en la consola (`boot1.vhd`).
- El lector de discos (GD-ROM): imágenes GDI y CHD leídas en el ARM del MiSTer (el programa MiSTer con el soporte de
  Dreamcast de `hps/main_mister/`) y servidas al core por DMA.
- **Desde la v0.3:** el disco se carga con "Load disc" en el OSD y se arranca con "Juego" (Play) en el menú de la BIOS,
  como en la consola, o con "Reset". El VMU del mando A guarda las partidas en la SD (`games/Dreamcast/boot2.vhd`), y
  siguen ahí al volver a cargar el core. La pantalla de licencia de SEGA sale con su color (comprobado en el
  simulador; en la placa no se anotó).
- **Desde la v0.4:** la raíz cuadrada de la FPU en 17 relojes en vez de 30 (el mismo resultado). En la placa, Crazy Taxi
  va "un poquitín" más fluido que en la v0.3 (el dueño).
- Salida de video directa (DV1) o analógica a un CRT de 15 kHz (RGB por SCART probado).

**Juegos probados en la placa**, con la velocidad a ojo del dueño (no medida), con la CPU a 73,6 MHz:

| Juego | Arranca | Velocidad percibida |
|---|---|---|
| Yukawa Treasure Hunt (GDI) | sí, desde la v0.1 | |
| Power Stone | sí | cerca del 80 % |
| Marvel vs. Capcom 2 | sí | la demostración cerca del 90 %; la selección de personajes muy lenta |
| Crazy Taxi | sí; guarda en el VMU (v0.3) | el juego cerca del 50 %; los menús casi normales; algo más fluido con la v0.4 |
| Virtua Tennis | sí | el juego cerca del 60 %; con la CPU a 90 MHz algo mejor, a 115,7 se rompen los gráficos |

En Crazy Taxi, un coche puede verse medio transparente al acercarse mucho; falta confirmar si es un efecto del juego. Más detalle en [`docs/compatibilidad.md`](docs/compatibilidad.md).

## Por qué va lento (medido en el simulador y en la placa)

En el simulador de la máquina entera, con una versión que cuenta dónde se va el tiempo (rama `claude/medir`,
[`docs/medir.md`](https://github.com/K470r/DreamCast-MiSTer/blob/claude/medir/docs/medir.md)), la primera pelea de
Power Stone sale a 30 imágenes por segundo: una cada dos campos. Ni la CPU ni el renderizador terminan una imagen en
un campo (16,7 ms). La CPU trabaja unos 26 ms por imagen, y casi la mitad de ese tiempo espera a la memoria y a la FPU,
sobre todo en el bucle que transforma los vértices. El renderizador tarda unos 20 ms en dibujarla. Para llegar a 60
harían falta las dos cosas: una CPU un 55 % más rápida y un renderizador un 20 % más rápido.

En la placa, con esa misma versión, la demostración de Crazy Taxi sale a unas 22 imágenes por segundo y el renderizador
está ocupado la mitad del tiempo: ahí lo que frena es la CPU.

El SH-4 de la consola va a 200 MHz y hace hasta dos instrucciones por reloj. El de este core va a 73,6 MHz (el OSD
deja subirlo a 90, 101 o 115,7 MHz, sin comprobar) y hace una o menos.

## Lo que falta o falla

- La velocidad de los juegos 3D (arriba).
- La FPGA va casi llena (96 % de los ALM) y los tiempos dependen de la semilla del Fitter: la v0.3 cumplió con la
  semilla 5 de 8, y la v0.4 con la semilla 5, la primera que se probó. Para que cupiera se quitaron la medida de video del menú de MiSTer (`MISTER_NO_VIDEO_CALC`) y la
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
| `games/Dreamcast/boot1.vhd` | otra copia de esa misma flash, con este nombre: el core guarda en ella la fecha, el idioma y los ajustes | 128 KB | no, pero sin ella no se guarda lo que la BIOS cambie en la flash |

**Lo que viene en el release:** `boot2.vhd`, un VMU vacío y formateado (128 KB). Va en `games/Dreamcast/boot2.vhd` y solo la primera vez: después guarda tus partidas. Sin él, los juegos dicen que no hay VMU.

**Tus discos:** imágenes de GD-ROM en formato **GDI** (el `.gdi` con sus pistas `trackNN` en la misma carpeta) o **CHD**, en cualquier carpeta dentro de `games/Dreamcast/`, y se cargan con "Load disc" en el OSD. **No sirven todavía:** CDI, ni un CDI pasado a CHD.

## Instalar, compilar

- Instalar el release en el MiSTer y volver atrás: [`docs/release-v0.4.md`](docs/release-v0.4.md).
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

# Sega Dreamcast for MiSTer

> **Work in progress, help welcome.** This core boots the real Dreamcast BIOS and commercial games from GDI and CHD
> disc images on a MiSTer (DE10-Nano). The published version is **v0.4** (2027-01-01, test release): v0.3 (the VMU
> with saves kept on the SD card and starting games from the BIOS menu) with a faster square root in the CPU. 3D games
> still run slower than on the console.
> All the work, the decisions and the tests are in [`docs/ESTADO.md`](docs/ESTADO.md) (in Spanish).

**There are no BIOS, flash or game files in this repository, and none will be added.** Everyone uses their own dump of
the BIOS (`dc_boot.bin`, 2 MB) and of the flash (`dc_flash.bin`, 128 KB) and their own discs.

## What works (tested on hardware)

- The BIOS: the boot animation with its music, the date and time screen, the menu, the standard controller over Maple
  and the menu sounds. The date and the settings are saved to the SD card as on the console (`boot1.vhd`).
- The disc drive (GD-ROM): GDI and CHD images read on the MiSTer's ARM (the MiSTer program with the Dreamcast support
  of `hps/main_mister/`) and served to the core by DMA.
- **Since v0.3:** the disc is loaded with "Load disc" in the OSD and started with "Play" in the BIOS menu, as on the
  console, or with "Reset". Pad A's VMU saves games to the SD card (`games/Dreamcast/boot2.vhd`), and they are still
  there after loading the core again. The SEGA license screen shows in colour (checked in the simulator; not noted on
  hardware).
- **Since v0.4:** the FPU's square root takes 17 clocks instead of 30 (same result). On hardware, Crazy Taxi runs "a
  tiny bit" smoother than on v0.3 (the owner).
- Direct video output (DV1) or analog output to a 15 kHz CRT (RGB over SCART tested).

**Games tested on hardware**, with the speed as the owner sees it (not measured), with the CPU at 73.6 MHz:

| Game | Boots | Perceived speed |
|---|---|---|
| Yukawa Treasure Hunt (GDI) | yes, since v0.1 | |
| Power Stone | yes | about 80 % |
| Marvel vs. Capcom 2 | yes | the demo about 90 %; the character select very slow |
| Crazy Taxi | yes; saves to the VMU (v0.3) | the game about 50 %; the menus almost normal; somewhat smoother with v0.4 |
| Virtua Tennis | yes | the game about 60 %; with the CPU at 90 MHz somewhat better, at 115.7 the graphics break |

In Crazy Taxi, a car can look half transparent when you get very close; it is not yet confirmed whether this is a game effect. More detail in [`docs/compatibilidad.md`](docs/compatibilidad.md) (in Spanish).

## Why it is slow (measured in the simulator and on hardware)

In the full-machine simulator, with a build that counts where the time goes (branch `claude/medir`,
[`docs/medir.md`](https://github.com/K470r/DreamCast-MiSTer/blob/claude/medir/docs/medir.md)), Power Stone's first
fight runs at 30 pictures a second: one every two fields. Neither the CPU nor the renderer finishes a picture within
one field (16.7 ms). The CPU works about 26 ms per picture, and almost half of that time it waits for the memory and the
FPU, mostly in the loop that transforms the vertices. The renderer takes about 20 ms to draw it. Reaching 60 would need
both: a CPU 55 % faster and a renderer 20 % faster.

On hardware, with that same build, Crazy Taxi's demo runs at about 22 pictures a second and the renderer is busy half
the time: there, the CPU is what holds it back.

The console's SH-4 runs at 200 MHz and does up to two instructions per clock. This core's runs at 73.6 MHz (the OSD
lets you raise it to 90, 101 or 115.7 MHz, not verified) and does one or fewer.

## What is missing or broken

- The speed of 3D games (above).
- The FPGA is almost full (96 % of the ALMs) and timing depends on the Fitter seed: v0.3 met timing with seed 5 of 8, and v0.4
  with seed 5, the first one tried.
  To make it fit, the video measurement for the MiSTer menu (`MISTER_NO_VIDEO_CALC`) and the "MiSTer time to flash"
  option were taken out.
- No HDMI scaler or 31 kHz for now. The controller icon looks odd in the menu.
- The SH-4 has no double-precision FPU, and colours are slightly off compared with Flycast. Games that need YUV video,
  shadows or the MMU do not work yet.
- The VMU does not show its screen. CDI discs: pending, last.

## Requirements

- A MiSTer (DE10-Nano) with an **SDRAM module** (any size): the sound RAM lives there.
- Your BIOS, your flash and your discs in `games/Dreamcast/` on the SD card (below, "What each user provides").
- The MiSTer program with Dreamcast support (it is not in the official one). It comes in the release;
  `hps/main_mister/` says how to build it and how to go back to the official one. **update_all (or downloader) puts
  the official program back and removes disc support.**

## What each user provides (not in the release)

None of this is in the release or the repository: the BIOS and the flash come from **your own console**, and the discs are your own dumps. Everything goes in the `games/Dreamcast/` folder of the MiSTer's SD card.

| File on the SD card | What it is | Size | Needed? |
|---|---|---|---|
| `games/Dreamcast/boot0.rom` | your console's BIOS (the dump often called `dc_boot.bin`, renamed) | 2 MB (2,097,152 bytes) | yes: the core does not start without it |
| `games/Dreamcast/boot1.rom` | your console's flash (the dump often called `dc_flash.bin`, renamed) | 128 KB (131,072 bytes) | yes: the BIOS needs it |
| `games/Dreamcast/boot1.vhd` | a second copy of that same flash, under this name: the core saves the date, language and settings in it | 128 KB | no, but without it nothing the BIOS changes in the flash is kept |

**Included in the release:** `boot2.vhd`, a blank, formatted VMU (128 KB). It goes in `games/Dreamcast/boot2.vhd`, only the first time: after that it holds your saves. Without it, games say there is no VMU.

**Your discs:** GD-ROM images in **GDI** format (the `.gdi` with its `trackNN` files in the same folder) or **CHD**, in any folder under `games/Dreamcast/`, loaded with "Load disc" in the OSD. **Not supported yet:** CDI, or a CDI converted to CHD.

## Install, build

- Installing the release on the MiSTer and going back: [`docs/release-v0.4.md`](docs/release-v0.4.md) (in Spanish).
- Building: Quartus Prime Lite **17.0.2** (the version of the MiSTer framework). Open `Dreamcast.qpf` and compile, or
  try several Fitter seeds with `tools\timing\semillas.bat` (Windows). The design is at the limit: `docs/ESTADO.md`
  says which seed met timing in each version.
- The full-machine simulator (Verilator, with your own BIOS and discs, comparison with Flycast): `sim/dc/` and
  `sim/dc/README.md`.

## How you can help

- Speed: fewer clocks per instruction in the SH-4 (the FPU, the cache, the memory) and a faster renderer.
- Room in the FPGA: logic that can be trimmed without removing features (`docs/recortes.md`).
- Testing more games (GDI or CHD of GD-ROM) and reporting what happens.
- Double-precision FPU, YUV video, MMU, HDMI and 31 kHz, the VMU screen, CDI discs.

See [`CONTRIBUTING.md`](CONTRIBUTING.md).

## Where it comes from and credits

NAOMI and Atomiswave are arcade boards derived from the Dreamcast: the same SH-4, the same PowerVR2 (Holly) and the same
AICA sound chip. This core starts from **decoryah**'s cores for those boards, which already run all of that on the
DE10-Nano's FPGA:

- [Arcade-Naomi_MiSTer](https://github.com/decoryah/Arcade-Naomi_MiSTer) (GPL-3): the base of this repository, with
  its history. The M2 cartridge, the 315-5881 chip, the MIE, the X76F100 and the MRAs were removed. The first commits
  in the history carry files from that repository that are no longer here: the NAOMI core's `.rbf` files in
  `releases/` and the NAOMI game screenshots in `docs/`.
- [Arcade-Atomiswave_MiSTer](https://github.com/decoryah/Arcade-Atomiswave_MiSTer) (GPL-3): the Maple controller
  (`rtl/holly_maple.sv`) and the memory map with the Dreamcast's sizes.
- The SH-4 is built on [HS3](https://github.com/ika-musume/HS3) by **ika-musume** (BSD-2, see
  `rtl/sh4/LICENSE.HS3`).
- The MiSTer framework (`sys/`) and [Main_MiSTer](https://github.com/MiSTer-devel/Main_MiSTer) are by **MiSTer-devel**.
- [Flycast](https://github.com/flyinghead/flycast) (GPL-2) is used only as a behaviour reference and, in the
  simulator, as an external library; its code is not copied.

All the credit for the SH-4, the renderer, the AICA and the DDR3 memory system goes to decoryah and ika-musume. The
Dreamcast work in this repository was done with help from Claude (Anthropic).

## License

GPL-3.0, like the cores it starts from (see `LICENSE`). The HS3-derived SH-4 keeps its BSD-2 license.

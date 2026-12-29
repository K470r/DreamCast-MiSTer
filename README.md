# Sega Dreamcast para MiSTer

> **En desarrollo, se aceptan manos.** Este core ya arranca la BIOS real de la Dreamcast y un primer juego desde un
> disco GDI en un MiSTer (DE10-Nano), probado en la placa el 2026-12-25. Falta mucho: ver "Lo que falta" y
> [`docs/ESTADO.md`](docs/ESTADO.md), donde está todo el trabajo, las decisiones y las pruebas.

**No hay BIOS, flash ni juegos en este repositorio, y no se van a agregar.** Cada quien usa su propio volcado de la
BIOS (`dc_boot.bin`, 2 MB) y de la flash (`dc_flash.bin`, 128 KB) y sus propios discos.

[English summary below.](#english-summary)

## Lo que funciona (probado en la placa)

- La BIOS: la animación de arranque con su música, la pantalla de fecha y hora, el menú, el mando estándar por Maple y
  los sonidos del menú. La fecha se guarda en la SD como en la consola (`boot1.vhd`).
- El lector de discos (GD-ROM): imágenes GDI y CHD leídas en el ARM del MiSTer (el programa MiSTer con el soporte de
  Dreamcast de `hps/main_mister/`) y servidas al core por DMA. El audio de CD (CDDA) y el subcódigo pasan sus pruebas
  en el simulador; en la placa todavía no se comprobaron.
- Juego probado: **Yukawa Treasure Hunt** (GDI). Se carga con "Load disc" en el OSD y después "Reset": entra directo
  al juego.
- Salida de video directa (DV1) o analógica a un CRT de 15 kHz (RGB por SCART probado).

## Lo que falta o falla

- Arrancar desde "Juego" (Play) en el menú de la BIOS con el disco metido en caliente: vuelve al menú tras unos
  segundos en negro. Mientras tanto: "Load disc" y luego "Reset" (`docs/instalar.md`).
- Ya hechos en ramas aparte, por unir cuando haya espacio en la FPGA: el VMU (memoria guardada en la SD,
  `claude/fase2-siguiente-vmu`) y la pantalla de licencia de SEGA, que hoy sale gris (`claude/fase2-siguiente`).
- La FPGA va casi llena (96 % de los ALM): para que cupiera se quitó la medida de video que usa el menú de MiSTer
  (`MISTER_NO_VIDEO_CALC`). Las opciones de espacio están en `docs/ESTADO.md`, "Opciones para que quepa".
- Sin escalador HDMI ni 31 kHz por ahora. El icono del mando se ve raro en el menú.
- El SH-4 no tiene FPU de doble precisión; hay un desvío de color frente a Flycast. Juegos que necesiten video YUV,
  sombras o la MMU no van todavía.
- Discos CDI: pendientes, al final.

## Requisitos

- MiSTer (DE10-Nano) con **módulo de SDRAM** (cualquier tamaño): la RAM de sonido vive ahí.
- En `games/Dreamcast/` de la SD: `boot0.rom` (tu BIOS), `boot1.rom` (tu flash) y una copia de la flash como
  `boot1.vhd` para guardar la fecha y los ajustes.
- El programa MiSTer con el soporte de Dreamcast (no está en el oficial): `hps/main_mister/` dice cómo armarlo y cómo
  volver al oficial.

## Compilar e instalar

- Quartus Prime Lite **17.0.2** (la versión del marco de MiSTer): abrir `Dreamcast.qpf` y compilar, o probar varias
  semillas del Fitter con `tools\timing\semillas.bat` (Windows). El diseño está al límite y los tiempos dependen de la
  semilla: `docs/ESTADO.md` dice cuál cumplió.
- Instalar en el MiSTer, cargar un disco y volver atrás: [`docs/instalar.md`](docs/instalar.md).
- El simulador de la máquina entera (Verilator, con la BIOS y discos propios, comparación con Flycast): `sim/dc/` y
  `sim/dc/README.md`.

## En qué se puede ayudar

- El arranque desde "Juego" con el disco metido en caliente (arriba): `docs/ESTADO.md` cuenta lo que se sabe.
- Espacio en la FPGA para unir el VMU: lógica que se pueda recortar sin quitar funciones.
- Probar más juegos (GDI o CHD de GD-ROM) y contar qué pasa, con el `logs/dreamcast_disc.log` del programa MiSTer de
  la rama `claude/fase2-siguiente`.
- FPU de doble precisión, video YUV, MMU, HDMI y 31 kHz, discos CDI.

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
SH-4, PowerVR2 and AICA) and ika-musume's HS3 SH-4. As of 2026-12-25 it boots the real BIOS (boot animation, music,
date screen, menu, controller) and a first game from a GDI disc image on real hardware: discs (GDI and CHD) are read
by a patched Main_MiSTer on the ARM side (`hps/main_mister/`) and served to the core's GD-ROM controller. Load the
disc with "Load disc" in the OSD, then "Reset". Known issues: starting a disc from the BIOS menu's "Play" after
inserting it returns to the menu; VMU and the SEGA license screen are done in separate branches and wait for FPGA
space (the design uses 96 % of the ALMs); no HDMI scaler or 31 kHz yet; no double-precision FPU, YUV video or MMU;
no CDI. Requirements: an SDRAM module and your own BIOS and flash dumps in `games/Dreamcast/` (`boot0.rom`,
`boot1.rom`, `boot1.vhd`). Build with Quartus Prime Lite 17.0.2. **No BIOS, flash or game files are or will be in
this repository.** The detailed log (in Spanish) is `docs/ESTADO.md`; install steps are in `docs/instalar.md`; how to
help is in `CONTRIBUTING.md`. License: GPL-3.0 (HS3-derived SH-4: BSD-2).

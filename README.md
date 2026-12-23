# Sega Dreamcast para MiSTer

> **En desarrollo.** En el simulador la BIOS real arranca hasta su menú principal; todavía no se probó en una placa ni
> lee discos. **El estado completo, las decisiones, cómo compilar y probar, y lo pendiente están en
> [`docs/ESTADO.md`](docs/ESTADO.md).**

**No hay BIOS ni juegos en este repositorio, y no se van a agregar.** Cada quien usa su propio volcado de la BIOS
(`dc_boot.bin`, 2 MB) y de la flash (`dc_flash.bin`, 128 KB), que el core carga desde `games/Dreamcast` en la SD.

## De dónde sale

La NAOMI y la Atomiswave son placas de arcade derivadas de la Dreamcast: el mismo SH-4, el mismo PowerVR2 (Holly) y el
mismo chip de sonido AICA. Este core parte de los cores de decoryah para esas placas, que ya corren todo eso en la FPGA
del DE10-Nano:

- [Arcade-Naomi_MiSTer](https://github.com/decoryah/Arcade-Naomi_MiSTer) (GPL-3): la base de este repositorio, con su
  historial completo. Se quitaron el cartucho M2, el chip 315-5881, la MIE, el X76F100 y los MRA.
- [Arcade-Atomiswave_MiSTer](https://github.com/decoryah/Arcade-Atomiswave_MiSTer) (GPL-3): de ahí viene el controlador
  Maple (`rtl/holly_maple.sv`), que la Dreamcast usa para mandos y VMU, y el mapa de memoria de la Atomiswave, que tiene
  los mismos tamaños que la Dreamcast (16 MB de RAM, 8 MB de VRAM, 2 MB de RAM de sonido).
- El SH-4 está construido sobre [HS3](https://github.com/ika-musume/HS3) de ika-musume (BSD-2, ver
  `rtl/sh4/LICENSE.HS3`).

Todo el mérito del SH-4, el renderizador, el AICA y el sistema de memoria DDR3 es de decoryah y de ika-musume.

## Plan

1. **Fase 1, BIOS:** macro `DREAMCAST`, mapa de memoria del área 0 (BIOS de 2 MB, flash de 128 KB con su máquina de
   comandos, módem ausente), GD-ROM que responde "sin disco", mando estándar de Dreamcast por Maple, tipo de cable
   (RGB, 15 kHz) y carga de `boot0.rom` / `boot1.rom` por el menú de MiSTer. Meta: ver el logo y el menú de la BIOS.
2. **Fase 2, GD-ROM:** interfaz ATA/paquetes completa, DMA de G1 y lectura de imágenes (GDI/CHD) desde la SD, lo que
   necesita también soporte en Main_MiSTer.
3. **Fase 3, VMU y periféricos:** memoria de VMU guardada en la SD, puertos 2 a 4, pistola, teclado.
4. **Fase 4, rendimiento y salida de video:** reloj del SH-4, HDMI, 31 kHz (VGA).

Los detalles técnicos están en `docs/dreamcast.md` y la investigación previa en `docs/investigacion-inicial.md`.

## Requisitos

- MiSTer (DE10-Nano) con **módulo de SDRAM** (cualquier tamaño): la RAM de sonido vive ahí.
- En `games/Dreamcast/`: `boot0.rom` (BIOS propia), `boot1.rom` (flash propia) y, para guardar la fecha y los ajustes
  como la consola, una copia de la flash como `boot1.vhd` (ver `docs/ESTADO.md`).
- Por ahora solo salida directa de video (DV1) o analógica a un CRT de 15 kHz, como el core de NAOMI.

## Licencia

GPL-3.0, igual que los cores de los que parte (ver `LICENSE`). El SH-4 derivado de HS3 conserva su licencia BSD-2.
El código de Flycast (GPL-2) solo se usa como referencia de comportamiento; no se copia en este repositorio.

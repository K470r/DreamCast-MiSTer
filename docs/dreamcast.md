# Dreamcast: notas de diseño

Este documento crece con el core. `docs/naomi_origen.md` es el documento del core de NAOMI del que parte este
repositorio; casi todo lo de ahí (SH-4, Holly, AICA, DDR3) sigue valiendo.

## Mapa de memoria del área 0 (fase 1)

| Dirección               | Dreamcast                      | Cómo se implementa                                  |
|-------------------------|--------------------------------|-----------------------------------------------------|
| 0x00000000-0x001FFFFF   | BIOS (2 MB, solo lectura)      | DDR3, cargada de `boot0.rom`                        |
| 0x00200000-0x0021FFFF   | Flash (128 KB, MBM29LV002)     | DDR3, cargada de `boot1.rom`, comandos tipo AMD     |
| 0x005F6800-0x005F69FF   | Registros de sistema de Holly  | `holly_sb.sv`                                       |
| 0x005F6C00-0x005F6CFF   | Maple                          | `holly_maple.sv`                                    |
| 0x005F7000-0x005F70FF   | GD-ROM (ATA en G1)             | `dc_gdrom.sv` (fase 1: "sin disco")                 |
| 0x005F7400-0x005F74FF   | DMA de G1                      | fase 2                                              |
| 0x005F7800-0x005F78FF   | DMA de G2                      | `holly_g2dma.sv`                                    |
| 0x005F8000-0x005F9FFF   | PowerVR2                       | `holly_pvr.sv`                                      |
| 0x00600000-0x006007FF   | Módem                          | lectura devuelve 0 (no hay módem)                   |
| 0x00700000-0x00707FFF   | Registros del AICA             | `aica_top.sv`                                       |
| 0x00710000-0x0071000B   | RTC del AICA                   | `aica_top.sv`                                       |
| 0x00800000-0x009FFFFF   | RAM de sonido (2 MB)           | SDRAM                                               |

## Carga desde el menú de MiSTer

Main_MiSTer carga sin cambios `boot0.rom` y `boot1.rom` de la carpeta del core (`games/Dreamcast`) con los índices
0x00 y 0x40. El core los copia a la DDR3 por el puerto de carga de `aw_sys` y suelta el reset cuando terminan.
Cada quien copia ahí su propio volcado: `dc_boot.bin` como `boot0.rom` y `dc_flash.bin` como `boot1.rom`.

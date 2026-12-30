# Dreamcast: notas de diseño

(El estado general, las decisiones y lo pendiente están en `docs/ESTADO.md`.)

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

## Estado de la fase 1 (2026-12-22)

- `aw_pkg.sv`: rama `DREAMCAST` con el mapa de DDR3 (BIOS 2 MB, flash 128 KB, 16 MB de RAM principal, 8 MB de VRAM,
  2 MB de RAM de sonido).
- `aw_bus.sv`: área 0 de Dreamcast; la flash responde a los comandos tipo AMD (programar, borrar sector o chip, leer
  el ID 0x04/0xB0) y el sector SA3 (0x1A000, datos de fábrica) queda protegido. El módem no existe: lee 0.
- `dc_gdrom.sv`: unidad GD-ROM sin disco (registros ATA y comandos SPI básicos), con su interrupción en ISTEXT bit 0.
- `holly_maple.sv`: mando estándar de Dreamcast (caps FE060F00, botones, gatillos y stick analógico) en los 4 puertos.
- `sh4_periph.sv`: puerto A con el tipo de cable (RGB, compuesto o VGA desde el OSD) y la respuesta al sondeo de la BIOS.
- Macros compartidos con la NAOMI: `SH4_ORA` (RAM del caché de operandos), `CH2_YUV` (conversor YUV), `SB_MMSEL1`,
  `SH4_VER`.
- `Dreamcast.sv`: carga `boot0.rom` y `boot1.rom`, mando de MiSTer a mando de Dreamcast, opción de cable en el OSD.
- `sim/dc/lint.sh`: revisión con Verilator del sistema y del top (pasa).
- `sim/dc/run_gdrom.sh`: prueba del GD-ROM sin disco (estado, REQ_STAT, sentido tras CD_READ, IDENTIFY; pasa).
  La máquina de comandos de la flash todavía no tiene prueba propia.

Falta para ver la BIOS en pantalla: probarla en simulación con un volcado propio y en la placa (necesita Quartus),
y guardar la flash en la SD.

## Arranque de la BIOS en el simulador (2026-12-22)

Con la BIOS y la flash propias de Edwin (fuera del repo), cable RGB y sin disco, `sim/dc` corrió 430 campos (unos
7 segundos de consola) sin una sola excepción del SH-4:
- Campo 152: la BIOS pregunta al GD-ROM (TEST_UNIT) y ve "sin disco".
- Campo 160: logo de Dreamcast en pantalla; la BIOS espera 100 cuadros a propósito.
- Campos 260 a 400: fundido a gris y a negro.
- Campo 410 en adelante: el fondo animado del menú (el agua azul en 3D), dibujado por el PowerVR2 del core.

- Campo 570: la pantalla "Set Date/Time" con 11/27/1998 00:00, texto y recuadro translúcido bien dibujados. Es lo que
  hace una consola con el reloj del AICA en cero (pila gastada): el core todavía no toma la hora de MiSTer.

Lo que falta mirar: una franja oscura bajo el logo donde va el texto de licencia, el sonido del arranque (los campos
260 a 580 salen en silencio; el sonido de inicio suena antes) y dar al reloj del AICA la hora de MiSTer para que la
BIOS no pida la fecha.

Hallazgo del simulador, ya corregido: el modelo de SDRAM usaba ráfagas de 4 con la RAM de sonido (aica_sdram.sv
programa ráfagas de 1), así que cada escritura repetía la mitad alta y la BIOS fallaba en el campo 134 al cargar el
programa del ARM.

## El reloj y la fecha (2026-12-22)

La BIOS pide la fecha aunque el reloj del AICA tenga la hora correcta: también mira la hora guardada en la
configuración del sistema de la flash (partición de usuario 0x1C000, bloque de id 5, bytes 2-5, segundos desde 1950,
CRC-16 en los bytes 62-63). En el simulador, con el reloj en 2026-12-22 16:50:

| Hora guardada en la flash | Resultado |
|---|---|
| 1998-11-27 00:00 (la de la flash del dueño) | pide la fecha (campo 590) |
| 30 días antes del reloj | pide la fecha, mostrando 11/27/1998 |
| la misma del reloj | menú principal con sus iconos y 12/22/2026 16:50 (campo 490) |

Escribir esa hora en la flash no es lo que hace la consola: allí solo la BIOS escribe la flash. Por eso (decisión del
dueño, 2026-12-23) el core trabaja así:

- **Reloj (siempre):** `dc_rtc.sv` convierte la primera hora que manda Main_MiSTer en la cuenta del AICA (segundos desde
  1950), como un reloj con la pila buena. La carga sobrevive a los resets; antes el reset de arranque la pisaba con
  RTC_INIT (arreglado en 95927f8).
- **Flash en la SD (modo fiel, por defecto):** `dc_flash_sd.sv`. Si existe `games/Dreamcast/boot1.vhd` (una copia de los
  128 KB del volcado propio de la flash, hecha una vez), Main_MiSTer la monta como imagen 1 al abrir el core, el core la
  carga en lugar de boot1.rom, y lo que la BIOS escriba en la flash (fecha, idioma, audio, ajustes de juegos) vuelve a
  ese archivo, sector por sector, al abrir el OSD o 3,3 s después de la última escritura. La primera vez la BIOS pide la
  fecha, la guarda, y los arranques siguientes la encuentran como una consola. Sin boot1.vhd la flash sale de boot1.rom
  y nada se guarda. Prueba: `sim/dc/run_flash_sd.sh <flash>` (montaje, guardado tras la pausa, al abrir el OSD,
  escrituras durante un guardado, imagen de solo lectura).
- **Quitado el 2026-12-30 para ganar espacio (106 ALM), a pedido del dueño; queda en el repositorio fuera de la compilación** (`rtl/dc_flash_time.sv`, su prueba y `tools/flash/dc_flash_time.py`; su bit del OSD, `status[19]`, queda libre). Era el atajo, opción del OSD "MiSTer time to flash" (Off por defecto; antes "Date from MiSTer in flash"; se toma al cargar la flash): `dc_flash_time.sv` mira la flash mientras
  llega (boot1.rom o boot1.vhd), anota el último bloque de configuración con CRC bueno y reescribe su hora y su CRC con
  la de MiSTer; la máquina espera mientras tanto (como mucho 1,6 s si la hora no llega). Ese cambio no se guarda en la
  SD. Prueba: `sim/dc/run_flash_time.sh <flash>` contra `tools/flash/dc_flash_time.py`; en el simulador,
  `dcsim --rtc s --flash-time`.

Lo que la BIOS tolera (simulador, flash con la hora guardada T y el reloj en T + Δ): con 1 hora, 2 días o 10 días va al
menú; con 30 días pide la fecha. En un arranque normal no reescribe la flash; al confirmar la fecha sí: escribe un bloque
de configuración nuevo (con la fecha elegida) y su mapa de bloques, y arranca de nuevo. Con el modo fiel eso es lo que
`dc_flash_sd.sv` guarda en boot1.vhd.

Con la flash que dejó la BIOS al confirmar la fecha, el arranque siguiente (el reloj una hora después de la fecha
puesta) va directo al menú, y también el que sigue a un reset del OSD (`dcsim --reset-at`): el reloj del AICA y la copia
de la flash en la DDR3 siguen en el reset, como en la consola.

## Decisiones de arquitectura: discos y VMU (2026-12-23)

### Discos (fase 2)

El trabajo se reparte entre el HPS y la FPGA, con una sola interfaz entre ambos para CHD y GDI.

- **HPS (Main_MiSTer):** abre la imagen (CHD v5 o GDI), arma la tabla de pistas (la zona de baja densidad y la de alta
  densidad desde el LBA 45000), descomprime y entrega sectores de 2352 o 2048 bytes. Se reaprovecha libchdr, que
  Main_MiSTer ya usa para PSX y Saturn. Falta revisar que lea los CHD de Dreamcast que hace chdman hoy: algunos usan
  compresión Zstd y metadatos de pista propios de GD-ROM. El ARM a 800 MHz sobra para la velocidad del GD-ROM (unos 1,8 MB/s).
- **FPGA (`dc_gdrom.sv`):** solo el controlador que ve la SH-4: los registros tipo ATA en el bus G1, la máquina de estados
  de los comandos SPI (leer TOC, leer sectores, estado), las interrupciones y el DMA. No sabe de archivos. Unos pocos
  cientos de ALMs; el búfer de sectores va en SDRAM o DDR3, porque la RAM de bloques está al 91 %.

### VMU

- **FPGA:** el VMU es un dispositivo más del bus Maple, junto al mando que viene del core de Atomiswave, con las funciones
  de memoria (información del medio, leer y escribir bloques) y, si se quiere, las de pantalla y reloj.
- **Datos:** los 128 KB de cada VMU van en SDRAM o DDR3. El HPS los carga al abrir el core y los guarda en un archivo de
  la SD, como los archivos de guardado de otros cores de MiSTer.
- **Pantalla de 48x32:** los juegos solo le mandan imágenes por Maple; se puede mostrar como un recuadro sobre el video
  o dejarla para después.
- **Fuera por ahora:** emular la CPU propia del VMU (la de los minijuegos con el VMU fuera del mando). Ningún juego la
  necesita para guardar o cargar partidas.

## Tiempos en Quartus (2026-12-22 y 23)

Compilaciones de Edwin en su Quartus 17.0.2 Lite (informes en la carpeta del proyecto, `quartus-2026-12-22/`): el core
cabe (93-94 % de ALMs, 91 % de bloques de RAM, 76-79 % de DSP). Falla el reloj de la CPU, que se firma a 73,6 MHz
como en NAOMI: −0,914 ns en la primera, −1,306 / −0,590 / −0,741 / −0,561 ns con las semillas 1 a 4; y con las
semillas también el reloj del sistema de 81 MHz por poco (−0,225 a −0,741 ns). Todas las rutas están en código heredado
y dependen de la ubicación; en NAOMI la CPU varió de −0,69 a +0,44 ns solo por semilla. Cambios exactos (Shannon, la
misma lógica con la entrada tardía fija y elegida al final):

- `int_pipe.sv`: la comparación de la dirección de salto predicha (pred_eq) como tercera entrada tardía de los carriles
  de avance (ocho en vez de cuatro); su selección final junto a ma_complete.
- `int_pipe.sv`: el bit T de ADDC, SUBC, ADDV, SUBV y NEGC elegido en el registro, como ya se hacía con t_mag.
- `aw2d_core.sv`: la posición del recorrido (wx_n, wy_n) hecha con cb_ready en 1 y en 0, y cb_ready elige al final.

Pruebas: las 122 de HS3 (`sim/sh4/run_hs3tb.sh`, que además comprueba cada reloj que los carriles y el bit T dan lo
mismo que la lógica original) y el arranque de la BIOS en el simulador con los cuadros idénticos a los de antes.

# Fase 2: el GD-ROM con disco

Diseño y avance de la lectura de discos. Empezado el 2026-12-24, en la rama `claude/fase2` (sale de
`claude/arranque`). El plan aprobado está en `docs/dreamcast.md` ("Decisiones de arquitectura: discos y VMU"): el HPS
lee la imagen (GDI o CHD) y entrega sectores; la FPGA solo hace de controlador del lector.

## Lo que pide la BIOS para arrancar un disco (medido en Flycast)

Referencia: Flycast como biblioteca (`sim/flycast/fcref`) con la BIOS y la flash del dueño y el disco de prueba de la
carpeta del proyecto (`dreamcast-fpga/discos/`, fuera de git: cuatro pistas, la de datos de alta densidad en el FAD
45000 y otra en el 541232, sectores de datos de 2048 bytes). Arranca: animación, el logo de licencia de SEGA y la
pantalla de título del juego (cuadros 600 a 750). Una traza local de los registros (no subida) da, en los primeros
15 s, solo estos comandos:

| Comando | Veces | Qué es |
|---|---|---|
| ATA EF | 2 | SET FEATURES (la BIOS pone el modo de transferencia; la lectura va por DMA: features 0x01) |
| SPI 00 | 9 | TEST UNIT |
| SPI 11 | 3 | REQ_MODE (8 bytes desde el 0x12: la versión del lector) |
| SPI 70 | 3 | comprobación de seguridad (sin datos) |
| SPI 71 | 3 | datos de seguridad (unos 1000 bytes) |
| SPI 14 | 6 | TOC de la zona de baja densidad y de la de alta (408 bytes) |
| SPI 30 | 11 | CD_READ, parámetro 0x24: solo datos, 2048 bytes, por FAD, con DMA |

Las lecturas llegan a la RAM principal por el DMA del G1 (`SB_GDSTAR` 0x5F7404, `SB_GDLEN` 0x5F7408, `SB_GDDIR`
0x5F740C, `SB_GDEN` 0x5F7414, `SB_GDST` 0x5F7418): por ejemplo 0x3800 bytes (7 sectores) a 0x8C008000.

## El comando 0x71 (seguridad)

La BIOS no acepta cualquier respuesta: con la respuesta en ceros (prueba local en Flycast) rechaza el disco y va al
menú. El formato lo documenta MAME (`src/devices/bus/ata/gdrom.cpp`, licencia BSD-3-Clause): la respuesta real son 43
bytes (el primero, 0x1F para un GD-ROM válido; la BIOS solo mira su bit 0x10) escondidos en el bloque, cada uno tras un
byte que dice cuántos saltar. Una respuesta **propia**, armada con ese formato (registros `00 03 dato` para los 43
bytes, ceros hasta 1012 bytes), arranca el disco en Flycast igual que la grabada. Así no hace falta copiar la tabla
de Flycast (GPL-2) ni la de MAME: el core la arma con la regla.

## Cómo llegan los sectores (MiSTer)

- **Bloques de hps_io:** como el core de PSX, el disco es una imagen montada en `hps_io` (la unidad 0, libre: la 1 es
  la flash `boot1.vhd`), leída por bloques. Main_MiSTer traduce el número de bloque a la pista y al archivo de la
  imagen (GDI ahora; CHD con libchdr después) y entrega 2048 bytes de datos (o 2352 para audio).
- **El TOC:** al montar, Main_MiSTer manda la tabla de pistas por `ioctl` (un índice propio), y el core arma con ella
  las respuestas de TOC, sesión y estado.
- **Main_MiSTer:** hace falta un soporte `support/dreamcast/` (montar `.gdi`/`.chd`, la tabla de pistas, la lectura de
  sectores) y llamarlo desde `user_io.cpp` como PSX. Es un cambio en Main_MiSTer, fuera de este repositorio.

## En la FPGA

- `dc_gdrom.sv`: el estado del disco (pausa o espera tras la comprobación), los comandos de la tabla de arriba, el
  TOC desde la tabla que manda el HPS, la respuesta 0x71 propia, y CD_READ por PIO y por DMA.
- El DMA del G1: copia los sectores del búfer a la RAM principal (DDR3) por el árbitro, con `SB_GDST`/`SB_GDLEN` y la
  interrupción de fin. Hoy `gd_start` termina de inmediato (`gd_done`).
- El búfer de sectores: unos pocos KB; los bloques de RAM están al 91 %, así que puede ir en SDRAM o DDR3.

## Hecho (2026-12-24)

- `hps/dc_disc.{h,cpp}` (código propio): abre un GDI (pistas de 2048 o 2352 bytes, FAD = LBA + 150), arma el bloque de
  información (TOC de las dos zonas, sesiones, formato) y lee 2048 bytes por FAD. Con el disco de prueba da el mismo TOC
  que Flycast en las dos zonas (salvo el control del final de la zona 0, que ahora es 4 como en Flycast).
- `rtl/dc_gdrom.sv` con disco: el bloque de información en una RAM de 512 x 16, el sector en una de 256 x 64, el estado
  "pausa" y el formato 8 tras el arranque, TOC y sesión desde el bloque, 0x71 propia, CD_READ por PIO (DRQ por sector,
  2048 bytes) y por DMA (el DMA del G1 escribe la RAM principal por el maestro 9 del árbitro, palabra de 64 bits por
  palabra; un DMA puede cortar a mitad de sector y el siguiente sigue). Sin disco responde como antes.
- Pruebas: `sim/dc/run_gdrom.sh` corre `tb_gdrom.sv` (sin disco, como antes) y `tb_gdrom_disc.sv` (con disco: arranque,
  TOC, 0x71 decodificada como la BIOS, dos sectores por PIO, tres por DMA en dos DMA con la memoria ocupada a ratos):
  todo bien.
- `aw_sys.sv` pasa el disco y conecta el maestro 9; `Dreamcast.sv`: la imagen 0 de hps_io (bloques de 512, cuatro por
  pedido: el bloque FAD x 4), el bloque de información por ioctl índice 0x80 y la entrada "Load disc" (S0, GDI) en el OSD.
  Sin el soporte en Main_MiSTer el lector queda vacío (el disco cuenta como puesto solo con el byte 0x343 del bloque).
- El simulador: `dcsim --gdi disco.gdi` hace de Main_MiSTer con `hps/dc_disc.cpp` (el bloque al arrancar, cada sector
  pedido tras unos 0,25 ms).

- Main_MiSTer: `hps/main_mister/` (el soporte `support/dreamcast/`, el parche con los tres enganches y cómo armarlo).
  Los archivos tocados compilan para ARM; falta compilar el programa entero con el compilador de Main_MiSTer y
  probarlo en la placa.
- `holly_sb.sv`: SB_GDSTARD (0x5F74F4) y SB_GDLEND (0x5F74F8), de solo lectura. La BIOS lee GDLEND tras cada lectura
  del disco (en Flycast: 0x3800, 0x4800, 0x800...). Se llevan por DMA: la dirección de inicio y 0 al empezar, la dirección
  más el largo y el largo al terminar. Durante la transferencia avanzan con ella: `dc_gdrom.sv` da `gd_step` con cada
  palabra de 8 bytes escrita y `holly_sb.sv` suma 8 a los dos; GDLEND se lee en pasos de 32 bytes (su máscara
  0x01ffffe0), como el hardware (Flycast los mueve por tramos de hasta 10 KB). Con un cartucho (Naomi, Atomiswave)
  `gd_step` es 0. Prueba: `sim/holly/run_holly_sb.sh` (43 de 43: inicio, tras 40 bytes 0x20 y +0x28, al final).
- CHD: `DcDisc::open_chd` (libchdr) lee los metadatos de pistas de chdman ('CHGD' de GD-ROM, 'CHT2'/'CHTR' de CD):
  las pistas van seguidas en el archivo, cada una rellenada a múltiplo de 4 cuadros de 2448 bytes; el audio va con las
  muestras en big-endian y se da vuelta. El chdman nuevo (0.264) llena los huecos de un GDI (la pista 1 llega hasta la 2,
  la 2 hasta la 3 en FAD 45150...; PAD dice cuánto es relleno), así que el final de cada pista para el TOC descuenta ese
  relleno; un CHD viejo de GD-ROM sin relleno lleva su pista 3 a FAD 45150. Con el disco de prueba pasado a CHD
  (`chdman createcd`) da el mismo bloque de información y los mismos 2352 bytes en los 8413 sectores del GDI
  (`hps/dc_disc_test.cpp`). En Main_MiSTer el CHD sale solo (usa su lib/libchdr); el simulador lo lee si está
  libchdr-dev. El OSD acepta GDI y CHD.
- Audio de CD (CDDA, 2026-12-24): `dc_gdrom.sv` atiende 20 (play: FAD o MSF, fin 0 = fin del disco, repeticiones,
  7 = seguir), 21 (seek: 1/2 pausa en un FAD, 3 parar, 4 pausa), 22 (scan: nada, como Flycast) y 40 (subcódigo:
  formato 1, el canal Q de 14 bytes: estado del audio 11/12/13/15, control, pista, tiempo en la pista, FAD; formato 0
  solo su encabezado de 100 bytes, sin el subcódigo crudo). Una lectura de datos (30) para el audio, como en Flycast.
  Los sectores de audio se piden enteros (2352 bytes) como bloques 0x80000000 + FAD x 8 (cinco bloques de 512, el último
  con relleno); van a un búfer de 8 KB en dos mitades, una sonando mientras la otra se llena, y sale una muestra estéreo
  por tic del reloj de muestras del AICA. El AICA las mezcla como su entrada externa (EXTS 0 y 1) con el nivel y paneo
  de las salidas 16 y 17 del DSP (0x2040, 0x2044), como el VolumePan de Flycast, antes de MVOL. La pista de cada
  posición sale del TOC del bloque de información (pistas 1 a 31). El estado del lector es 3 mientras suena y pausa al
  terminar. `hps/dc_disc.cpp` `read_blocks` arma los bloques (datos o audio) para Main_MiSTer y el simulador.
  Pruebas: `tb_gdrom_disc.sv` reproduce 3 sectores (1764 muestras bien, subcódigo durante y al final),
  `sim/aica/run_exts.sh` (la mezcla contra la fórmula de Flycast en cinco casos), `hps/dc_disc_test.cpp` (los bloques
  del GDI y del CHD de prueba traen sus sectores).
- Arranque del disco de prueba en el simulador (2026-12-24, CHD): la BIOS manda 00, 11, 13, 70, 71, 14, 30 como en
  Flycast, pasa la comprobación con nuestra 0x71 y lee por DMA con los mismos largos (GDLEND 0x3800, 0x4800, 0x800,
  0x800, luego 0xA1800 de una vez). Ahí el SH-4 se detenía: el arranque del disco escribe CCR = 0x92B y pone su pila en
  la RAM de la caché de operandos (0x7C000000, CCR.ORA), y en `sh4_l2.sv` la respuesta a esas lecturas (el estado
  S_ORD) estaba solo para NAOMI, mientras que tomarlas iba con SH4_ORA: en el Dreamcast la lectura no recibía respuesta
  nunca. Arreglado (S_ORD con SH4_ORA). La BIOS no usa esa RAM para leer, por eso el menú andaba; cualquier juego que
  la use se colgaba también en la placa. Prueba nueva: `sim/dc/tests/bare/cache_wt.c` (CCR 0x92B y el bucle de borrado
  del disco con la pila en la RAM de la caché y en la principal): se colgaba, ahora pasa. Para depurar el lector:
  `VWAIVE=+define+DC_GDDBG ./build.sh` imprime sus comandos, sus DMA y su estado cada 4 M relojes.
- **El disco arranca en el simulador (2026-12-24, corrida g10: 34754f2, el CHD de Yukawa, la flash con la fecha):**
  la BIOS muestra su logo con la animación, lee el disco (desde el campo ~630), se desvanece a gris hacia el 710, carga
  y corre el arranque del disco (IP.BIN, campo ~720, donde antes se colgaba), que espera sus 2 s con el temporizador TMU
  hasta el campo ~860, y en el 870 el SH-4 ya ejecuta el programa del juego (PC 0x8C0100F0, 1ST_READ.BIN) y vuelve a
  leer el disco. Diferencia con Flycast: Flycast muestra la pantalla "SEGA, produced by or under license" durante esa
  espera; aquí queda gris. Visto con la traza de registros y el frame buffer (`dcsim --fb --trace-regs`): IP.BIN
  apaga la imagen en el campo 711 (FB_R_CTRL 0x0C, VO_CONTROL en blanco, el borde 0xC0C0C0), dibuja la pantalla en
  un búfer de 640x480 a 32 bits en la RAM (0x8CED4000: primero el fondo 0xC0C0C0, luego el logo y el texto), lo copia
  a la VRAM (0xA5200000, FB_R_SOF1 = 0x200000) y en el 726 la enciende (FB_R_CTRL 0x0D). Una primera lectura (que en la VRAM
  solo estaba el fondo) fue errónea: el búfer y la VRAM tienen la pantalla completa (volcados del simulador en los
  campos 726, 730 y 745, la VRAM decodificada con su intercalado de 32 bits). Las causas, en la copia de la PVR que
  pasa una imagen dibujada por la CPU a la salida de video (`holly_pvr.sv`, `copy_mode`), eran dos (rama
  `claude/licencia`, 2026-12-24): (1) la copia no corría, porque 0x200000 era donde la BIOS había hecho su último
  render y la PVR creía mostrar ese render (`shows_render`); ahora apagar la salida (FB_R_CTRL bit 0 a 0) olvida los
  renders anteriores (`rsof_n`); (2) con la copia corriendo salía igual de gris: el paso entre líneas de una imagen
  entrelazada de 640 a 32 bits con las líneas del otro campo en medio (FB_R_SIZE 0x2813BE7F: 639 + 641 = 1280
  palabras) no cabía en los 10 bits de `fstride` y quedaba en 256, así que la copia repetía las primeras filas, todas
  grises. Ahora `fstride` tiene 11 bits. Reproducido en Python con la VRAM del campo 730: con paso 256 la imagen sale
  de un solo color, igual que el simulador; con 1280, la pantalla de licencia. En el arranque completo con el arreglo (corrida l5)
  la pantalla de licencia se ve en el campo 740 (`capturas/yukawa_licencia_sega_campo740.png` en la carpeta del
  proyecto). La corrida con 8511d2d (reposo 0x82, GDLEND por tramos) va
  igual hasta donde llegó. Después el juego dibuja con la PVR: pantalla negra en el 900 y "PRESENTED BY SEGA" en el
  1020 (`capturas/yukawa_presented_by_sega_campo1020.png` en la carpeta del proyecto), que se desvanece, y en el
  1220 aparece el título del juego, el cofre del tesoro con "© SEGA ENTERPRISES, LTD., 1999"
  (`capturas/yukawa_titulo_campo1220.png`). **El primer disco arranca hasta su título en el simulador.**
- Tiempos del arranque con disco en Flycast (ciclos del SH-4 a 200 MHz): la BIOS saluda al lector a los 0,08 s (EF dos
  veces, luego paquetes A0) y lo lee de verdad desde los 8,85 s, con la animación ya hecha; el título del juego sale
  hacia el cuadro 600-750. En el core el lector está ocupado el primer segundo, así que el saludo de los 0,65 s (campo 39)
  cae en ese tiempo: la BIOS lee el estado (0) y espera, como sin disco.
- Estado tras el giro (resuelto en la rama, 2026-12-24): antes el core quedaba siempre en "pausa" (0x81) y Flycast
  arranca en "reposo" (0x82). Ahora, como Flycast (`gd_setdisc` y `GDRomschd`): reposo si el disco estaba al empezar a
  girar (un reset con el disco puesto, o un disco metido con el lector quieto), pausa si llega mientras gira. Prueba:
  `tb_gdrom_disc.sv` (los tres casos, y sacar el disco: 0x07).

## Orden de trabajo

1. En el simulador: el modelo del HPS en `dcsim` lee el GDI y atiende las lecturas de bloque y el envío del TOC.
2. `dc_gdrom.sv` con disco: TOC, sesión, estado, 70/71, CD_READ por PIO.
3. El DMA del G1.
4. Arrancar el disco de prueba en el simulador y comparar con Flycast.
5. El soporte en Main_MiSTer y la prueba en la placa.
6. Audio de CD (CDDA: CD_PLAY por el AICA) y CHD: hechos en simulación (2026-12-24); falta probarlos en la placa y lo
   que pidan los juegos.

## Tiempos (2026-12-24)

La primera compilación de esta rama falló el reloj del sistema por unos 8 ns: el GD-ROM armaba la palabra del registro
de datos (con una división entre 3) y ejecutaba cada comando SPI (con las conversiones MSF y sus comparaciones) en un
solo reloj. Desde el arreglo: la lectura del registro de datos espera cinco relojes (sus bytes son registros, calculados por una sola lógica en relojes alternos desde el recorte para el ajuste; la tabla de pistas está en una RAM de bloque), y tras la
última palabra del paquete el lector está ocupado (BSY, estado `G_EXE`) seis relojes mientras calcula los números del
comando, como un lector real que tarda en tomarlo. Detalle y medidas en `docs/ESTADO.md`, "Tiempos de la fase 2".

## Posiciones en 20 bits (2026-12-25)

Para que la fase 2 quepa en la FPGA, el lector guarda los FAD en 20 bits (el último sector de un GD-ROM está hacia el
FAD 549.150, por debajo de 2^20 = 1.048.576) y convierte MSF a FAD con una sola lógica, para el principio (bytes 2..4)
y el final (bytes 8..10) en relojes alternos. El comando SPI corre siete relojes después de su última palabra (BSY
mientras tanto). Las respuestas (estado 0x10, subcódigo 0x40) dan el byte alto del FAD con sus cuatro bits altos en 0,
como antes con cualquier disco. Commits ca4d3a8 y b275ab1 (rama `claude/fase2-recorte2`); pruebas en
`tb_gdrom_disc.sv`; el detalle en `docs/ESTADO.md`, "Opciones para que quepa".


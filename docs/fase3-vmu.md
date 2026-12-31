# Fase 3: VMU (diseño, 2026-12-24)

Plan aprobado por el dueño el 2026-12-23 (`docs/dreamcast.md`, "Decisiones de arquitectura: discos y VMU"). Aquí el
detalle para hacerlo, sacado del comportamiento de Flycast (`core/hw/maple/maple_devs.cpp`, `maple_sega_vmu`, y
`maple_devs.h`; GPL-2, solo como referencia de comportamiento, sin copiar código).

Estado (rama `claude/vmu`, 2026-12-24):

- **El VMU en el Maple:** hecho y probado aparte (`sim/dc/run_maple_vmu.sh`: el mando con remitente 0x21, el estado y
  el estado completo, la información del medio sin formato y con formato, la escritura de un bloque en sus cuatro
  fases y su lectura, una marca por palabra escrita con su sector, el reloj, el error fuera de los 128 KB, y sin VMU
  en el bus B). El reloj del VMU responde una fecha fija (1999-01-01 00:00:00) por ahora.
- **En la SD:** `rtl/dc_vmu_sd.sv` carga `boot2.vhd` (imagen 2, `VDNUM=3` en `Dreamcast.sv`) en la memoria del VMU y
  escribe de vuelta los sectores tocados tras 3,3 s sin escrituras o al abrir el OSD, como la flash. Usa el puerto de
  DDR3 del Maple, que `aw_sys.sv` le presta solo con el Maple quieto (`vsd_own`; una lista que llega mientras espera,
  `pause`). El VMU está en su ranura (`vmu` del bus A) cuando la imagen terminó de cargar; sin archivo no hay VMU.
  Prueba: `sim/dc/run_vmu_sd.sh` (montaje, guardado tras la pausa y al abrir el OSD, escrituras durante un guardado,
  solo lectura, sin imagen).
- **Un VMU nuevo:** `tools/vmu_blank.py SALIDA` crea uno vacío y formateado (bloque raíz, FAT y directorio según el
  formato documentado). Hay uno hecho en la carpeta del proyecto, `dreamcast-fpga/vmu/boot2.vhd`, para copiar a
  `games/Dreamcast/boot2.vhd` en la SD del MiSTer.
- `dcsim --vmu` pone un VMU en el puerto A del simulador (su memoria empieza en ceros: sin formato); `--vmu-file f`
  lo carga de un archivo de 128 KB (como `boot2.vhd`). Con `VWAIVE=+define+DC_MAPLEDBG ./build.sh` el simulador
  imprime cada trama al VMU (comando, función, posición, respuesta). Primera corrida (2026-12-24, la BIOS sin disco y
  el VMU vacío de `vmu_blank.py`): la BIOS lo encuentra hacia el campo 90 y le pide su estado (respuesta 5, 28
  palabras). Hasta el menú (campo 900, `capturas/bios_menu_con_vmu_campo900.png` en la carpeta del proyecto, fuera de
  git) la BIOS le pide la información del medio (0x0A, respuesta 8 con 7 palabras), lee el bloque raíz (255), la FAT
  (254) y los 13 bloques del directorio (253 a 241), un bloque por trama (0x0B, 130 palabras cada una), y le manda la
  imagen de su pantalla (0x0C de la pantalla, respuesta 7): lo que hace con un VMU formateado. Desde ese estado, con
  el guion `sim/dc/tests/menu_file.maple` (derecha y A: el icono File), el gestor de archivos muestra el VMU en A-1 con
  "200 Free" (campo 970, `capturas/bios_archivos_vmu_a1_200libres.png`). Falta: guardar y cargar desde un juego, y la
  placa.
- **Falta:** probarlo con la BIOS en el simulador completo (el gestor de archivos) y en la placa; la pantalla del VMU y
  su reloj con la hora de MiSTer.

## Dónde va

- **Maple (`holly_maple.sv`, solo con `DREAMCAST`):** el VMU es la subunidad 1 del mando de cada bus (la ranura de
  expansión 1). Una trama con destinatario `bus<<6 | 0x01` va al VMU; las de `bus<<6 | 0x20` siguen yendo al mando.
- **El mando avisa del VMU:** en la cabecera de su respuesta, el byte del remitente lleva el destinatario de la trama
  con las subunidades conectadas en los bits 4:0 (Flycast `RawDma`: `if (reci & 0x20) reci |= maple_GetAttachedDevices`),
  así que con un VMU en la ranura 1 el mando responde `0x21` en vez de `0x20`. Sin eso la BIOS no busca el VMU.
- **Memoria:** 128 KB por VMU en DDR3, en la zona libre del mapa de Dreamcast (`aw_pkg.sv`, `CART_BASE`, byte
  0x24400000, "sin uso"): VMU del bus b en `CART_BASE + b * 128 KB`. Los bytes van en el orden del archivo (byte 0 en
  los bits 7:0 de la palabra de 64 bits), que es el orden en que salen por Maple.
- **La SD:** como la flash (`dc_flash_sd.sv`): `games/Dreamcast/boot2.vhd` (128 KB, el VMU del bus A) lo monta
  Main_MiSTer solo al abrir el core (`user_io.cpp` monta `boot1.vhd` a `boot3.vhd` en las imágenes 1 a 3), así que hace
  falta `VDNUM=3`. Se carga en la DDR3 al montarse y se escriben de vuelta los sectores tocados, tras una pausa o al
  abrir el OSD. Sin el archivo el VMU funciona hasta apagar.
- **VMU sin formato:** Flycast llena un VMU vacío con una imagen formateada que trae comprimida. Aquí: el soporte de
  Main_MiSTer o una herramienta crea `boot2.vhd` formateado (bloque raíz 255, FAT 254, directorio 253-241, según el
  formato documentado), o se deja a la BIOS si lo formatea (por comprobar en el simulador).

## Lo que responde el VMU (por comando)

Códigos de respuesta: 5 estado, 6 estado completo, 7 respuesta simple, 8 datos, 0xFE función desconocida, 0xFD comando
desconocido, 0xFC repetir, 0xFB error de archivo.

- **1 (pedir dispositivo) / 2 (estado completo):** funciones 0x0E000000 (almacenamiento 0x02, pantalla 0x04, reloj
  0x08); datos de función 0x403F7E7E (reloj), 0x00100500 (pantalla), 0x00410F00 (almacenamiento); región 0xFF,
  dirección 0; nombre (30 bytes), marca (60 bytes), consumo 0x007C y 0x0082. El estado completo añade el texto de
  versión de la BIOS del VMU.
- **3, 4 (reset, apagar):** respuesta simple.
- **0x0A (información del medio):** almacenamiento: los 24 bytes del bloque raíz desde 0x40 (bloque 255), o unos valores
  fijos si ahí no dice 0x00FF (VMU sin formato). Pantalla: 47, 31, 0x10, 2 (48x32, un color).
- **0x0B (leer bloque):** almacenamiento: la función, la palabra de posición tal cual y los 512 bytes del bloque (130
  palabras). La palabra de posición trae la partición en el byte 0, la fase en el 1 y el bloque en los bytes 2 (alto) y
  3 (bajo). Reloj: 8 bytes con la fecha (año en dos bytes, mes, día, hora, minuto, segundo, 0); aquí vendría de la hora
  de MiSTer como el reloj del AICA.
- **0x0C (escribir bloque):** almacenamiento: los datos de la trama van a `bloque * 512 + fase * 128` (cuatro fases de
  128 bytes por bloque); fuera de los 128 KB, error de archivo. Pantalla: la imagen de 48x32 (192 bytes); mostrarla es
  para después. Respuesta simple.
- **0x0D (último error, fin de escritura) y 0x0E (fijar condición, el pitido):** respuesta simple.

## Pruebas previstas

- Un banco de pruebas de `holly_maple.sv` con listas de comandos en memoria (pedir dispositivo al mando con y sin VMU,
  información del medio, leer y escribir un bloque en sus cuatro fases, comprobar los bytes en la DDR3 de mentira).
- En el simulador completo: el gestor de archivos de la BIOS mostrando el VMU, y un juego guardando y cargando.

## Recursos

El core está al 93 % de ALMs y al 91 % de bloques de RAM: el VMU no lleva memoria propia (todo en DDR3, por el mismo
maestro del Maple) y su estado (28 palabras) va en una tabla como la del mando.

## Tiempos (2026-12-24)

Medido con Yosys (`tools/timing/profundidad/`, en la rama de la fase 2): el guardado del VMU (`dc_vmu_sd.sv`) buscaba
el sector sucio con un bucle de `if` de 16 niveles, el mismo de la flash en la SD; ahora el bit más bajo aislado
(`low16`), 7 niveles. El Maple con VMU daba la dirección de memoria (base + desplazamiento por estado + la base de la
DDR3) sin registro hacia el árbitro, 13 a 15 niveles contra 9 en 8bf4eea; ahora sale de un registro y cada acceso
empieza un reloj después de entrar a su estado (`st_d`). Pruebas `run_maple_vmu.sh` y `run_vmu_sd.sh`: bien.

## Ajuste (2026-12-24)

La fase 2 no cupo en el chip (ver `docs/ESTADO.md`, "El ajuste de la fase 2"). El guardado del VMU, como el de la flash,
marca ahora grupos de 8 sectores (4 KB, 32 marcas) en vez de cada sector (256): un grupo marcado guarda sus 8
sectores seguidos. Medido con Yosys antes de este cambio, la rama añade unos 700 LUT en el Maple (`holly_maple.sv`:
el VMU, sus respuestas y el estado más ancho) y el guardado (`dc_vmu_sd.sv`, como la flash en la SD). Falta compilarla
sobre la fase 2 ya recortada para saber si cabe. Prueba `run_vmu_sd.sh`: bien.


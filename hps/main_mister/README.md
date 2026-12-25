# Soporte de Dreamcast para Main_MiSTer

El core lee los discos por el HPS (ver `docs/fase2-gdrom.md`). Main_MiSTer, el programa del ARM de MiSTer, necesita
este soporte para abrir un GDI y entregar sus sectores. No está en el Main_MiSTer oficial: hay que compilarlo con él.

## Archivos

- `support/dreamcast/dreamcast.{h,cpp}`: montar o sacar el disco (la entrada "Load disc", S0, del OSD del core) y
  leer los bloques que pide el core (imagen 0, bloques de 512 bytes: el bloque FAD x 4 + n es la cuarta parte n de los
  2048 bytes del sector FAD).
- `../dc_disc.{h,cpp}`: el lector de GDI y CHD, el mismo que usa el simulador (`sim/dc/dcsim.cpp --gdi`). Se copian junto a
  los de arriba, en `support/dreamcast/`.
- `main_mister.patch`: los tres enganches en Main_MiSTer (hecho contra el commit 8b6dfa4 de
  github.com/MiSTer-devel/Main_MiSTer): `support.h` incluye `dreamcast.h`; `menu.cpp` llama a `dreamcast_mount_cd` al
  elegir un archivo en S0 del core "Dreamcast"; `user_io.cpp` llama a `dreamcast_read_cd` en las lecturas de la imagen 0.

## Cómo armarlo

```
git clone https://github.com/MiSTer-devel/Main_MiSTer
cd Main_MiSTer
git apply ../DreamCast-MiSTer/hps/main_mister/main_mister.patch
mkdir -p support/dreamcast
cp ../DreamCast-MiSTer/hps/main_mister/support/dreamcast/* ../DreamCast-MiSTer/hps/dc_disc.* support/dreamcast/
make
```

Con el compilador que usa Main_MiSTer (`arm-none-linux-gnueabihf`, gcc 10; con el gcc 13 de Ubuntu el programa
entero no compila, por `input.cpp` con el `time_t` de 64 bits y `scaler.cpp`).

## La compilación del 2026-12-24

- **Main_MiSTer:** commit 8b6dfa491c8c3f1e7d4fceca295c282bafa647c8 (2026-12-23) de github.com/MiSTer-devel/Main_MiSTer,
  con `main_mister.patch` y los archivos de `support/dreamcast/` de la rama `claude/fase2` en 5644496.
- **Compilador:** el oficial de ARM, "GNU Toolchain for the A-profile Architecture 10.2-2020.11",
  `gcc-arm-10.2-2020.11-x86_64-arm-none-linux-gnueabihf.tar.xz` (104.607.124 bytes) de developer.arm.com
  (`/-/media/Files/downloads/gnu-a/10.2-2020.11/binrel/`, que redirige a armkeil.blob.core.windows.net), la versión que
  nombra el `Makefile` de Main_MiSTer (gcc 10.2.1). Verificado con el `.asc` que publica ARM al lado: MD5
  14f706db78cfb43aafed9056174572b0.
- **Pasos:** los de arriba y `PATH=.../gcc-arm-10.2-2020.11-x86_64-arm-none-linux-gnueabihf/bin:$PATH make`. Compila
  entero, sin avisos en los archivos de Dreamcast; el CHD entra solo (`DcDisc::open_chd` con la libchdr de Main_MiSTer).
  El programa pide las mismas bibliotecas que el oficial y glibc hasta 2.29.
- **Resultado:** `bin/MiSTer`, 1.600.608 bytes, SHA-256
  d9c60e9161b9f43ab8c41a7f0b655ddf39b836e5f38bfa7fdae18f826d953417. Está en la carpeta del proyecto,
  `dreamcast-fpga/main_mister/MiSTer` (con `MiSTer.sha256`), fuera de git.

## Instalarlo en el MiSTer (y volver al oficial)

1. Con la SD del MiSTer en el PC (o por la red del MiSTer), en la raíz de la SD (`/media/fat`): copiar el `MiSTer` que
   hay a `MiSTer.oficial` (la copia para volver).
2. Poner el `MiSTer` nuevo en su lugar y comprobar su SHA-256 (en Windows: `certutil -hashfile MiSTer SHA256`).
3. Reiniciar el MiSTer. El soporte solo actúa con el core "Dreamcast"; los demás cores siguen igual.
4. Para volver: copiar `MiSTer.oficial` sobre `MiSTer` y reiniciar. El actualizador de MiSTer (update_all o
   downloader) también pone el oficial, así que tras actualizar hay que volver a poner este.

El disco necesita además el .rbf de la rama `claude/fase2` (con la entrada "Load disc" en el OSD).

## Lo que hace

1. Al elegir un `.gdi` o un `.chd` en "Load disc": lo abre (`DcDisc::open`; el CHD con la libchdr que trae Main_MiSTer,
   que `dc_disc.cpp` encuentra sola desde `support/dreamcast/`), manda el bloque de información al core por ioctl
   (índice 0x80, 1024 bytes) y monta la imagen 0 con el tamaño del disco. El core toma el disco como puesto al ver el
   byte 0x343 del bloque en 1, y el lector "gira" un segundo antes de mostrarlo.
2. Cada lectura del core: el sector FAD = bloque / 4, 2048 bytes de datos (un sector de audio: sus primeros 2048).
3. Al sacar el disco (un nombre vacío): el bloque en ceros y el tamaño 0.

Pendiente: audio de CD, el cambio de disco con el juego andando.

## El registro de lecturas del disco (2026-12-25, rama `claude/fase2-siguiente`)

`dreamcast.cpp` escribe en `/media/fat/logs/dreamcast_disc.log` una línea por cada montaje ("mount", "no disc") y por
cada tanda de lecturas seguidas que pide el core (datos: el FAD del primer sector y cuántos bloques de 512 bytes;
audio: el FAD y sus bloques), con los segundos desde el primer montaje. Sirve para ver en una prueba en la placa hasta
dónde lee la BIOS o el juego antes de fallar, sin recompilar el core. Compilado como el de arriba (mismo commit de
Main_MiSTer y compilador): `bin/MiSTer`, SHA-256 6bb5c07b8e78e95b36cd0583c21fc477702f30267c6803e655738f9bb3e31dba,
en la carpeta del proyecto como `dreamcast-fpga/main_mister/MiSTer_registro`, fuera de git. Sin probar en la placa.


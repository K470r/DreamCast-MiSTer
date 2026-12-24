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

Con el compilador que usa Main_MiSTer (`arm-none-linux-gnueabihf`, gcc 10). Probado aquí (2026-12-24) solo en parte:
los cuatro archivos tocados o nuevos compilan para ARM con el gcc 13 de Ubuntu; el programa entero no, por errores en
archivos que no tocamos (`input.cpp` con el `time_t` de 64 bits de Ubuntu, `scaler.cpp` con gcc 13).

## Lo que hace

1. Al elegir un `.gdi` o un `.chd` en "Load disc": lo abre (`DcDisc::open`; el CHD con la libchdr que trae Main_MiSTer,
   que `dc_disc.cpp` encuentra sola desde `support/dreamcast/`), manda el bloque de información al core por ioctl
   (índice 0x80, 1024 bytes) y monta la imagen 0 con el tamaño del disco. El core toma el disco como puesto al ver el
   byte 0x343 del bloque en 1, y el lector "gira" un segundo antes de mostrarlo.
2. Cada lectura del core: el sector FAD = bloque / 4, 2048 bytes de datos (un sector de audio: sus primeros 2048).
3. Al sacar el disco (un nombre vacío): el bloque en ceros y el tamaño 0.

Pendiente: audio de CD, el cambio de disco con el juego andando.

# Release v0.4 (versión de prueba, 2027-01-01)

La rama `claude/fsqrt-raiz` compilada en la semilla 5: la v0.3 con la raíz cuadrada de la FPU más rápida, y nada más.
Cumple todos los tiempos. Es una versión de prueba (prerelease). Lo publica el dueño en GitHub (Releases): desde la
sesión de Claude GitHub no deja crear releases.

## Qué trae frente a la v0.3

- **La raíz cuadrada de la FPU en menos relojes:** `fsqrt` de 30 a 17 relojes y `fsrra` de 47 a 34, con el mismo
  resultado bit a bit (`sim/sh4/run_fsqrt.sh`: 18,9 millones de `fsqrt` y 4,2 millones de `fsrra` iguales a la unidad
  anterior y a `sqrtf`). Es lo que más espera la CPU en Crazy Taxi (`docs/ESTADO.md`, "La raíz cuadrada de dos bits por
  reloj").
- En la placa (el dueño, Crazy Taxi a 73,6 MHz): "Se nota un poquitín mas de fluidez que en la 0.3", y la música de la
  intro va un poco mejor. En el simulador, Crazy Taxi hace un 3 % más de trabajo en la demostración (hasta un 14 % en
  la escena de las distancias); Power Stone casi igual. Es una mejora pequeña: los juegos siguen más lentos que en la
  consola.
- Todo lo demás es la v0.3: el mismo VMU, el mismo `boot2.vhd` y el mismo programa MiSTer.

## Archivos

| Archivo | SHA-256 | De dónde sale |
|---|---|---|
| `Dreamcast_20270101.rbf` | 4dad13b45bc98be72e163765791e57b25465965dc5068415676acd75d3944158 | Commit 6cdde9a (rama `claude/fsqrt-raiz`; lo que va a `main` tiene la misma lógica, solo cambia la documentación), Quartus Prime Lite 17.0.2, semilla 5 del Fitter (`tools\timing\semillas.bat`): setup sistema +0,077 ns, CPU +0,247 ns; hold (el peor +0,128), recovery, removal y ancho de pulso cumplen; 40.392 ALM (96 %) (`docs/ESTADO.md`). La suma es la del archivo `output_files\semilla_5\Dreamcast.rbf` de esa compilación (la sacó el dueño con `certutil`). La fecha del nombre es la que muestra el menú de MiSTer; la v0.3 ya usa la del 2026-12-31. |
| `MiSTer` | d9c60e9161b9f43ab8c41a7f0b655ddf39b836e5f38bfa7fdae18f826d953417 | El mismo de la v0.1 y la v0.3 (`docs/release-v0.3.md`). |
| `boot2.vhd` | 9e156552362b6221dd78d58b72bd4b98e3a10293c2616012faea41acd1eec7c3 | El mismo VMU vacío de la v0.3, hecho con `tools/vmu_blank.py`. No trae nada de la consola. |
| `SHA256SUMS.txt` | | las tres sumas de arriba |

No hay BIOS, flash ni juegos en el release: cada quien pone los suyos.

## Lo que pone cada usuario (no viene en el release)

Nada de esto va en el release ni en el repositorio: la BIOS y la flash salen de **tu propia consola**, y los discos son tus propios volcados. Todo va en la carpeta `games/Dreamcast/` de la SD del MiSTer.

| Archivo en la SD | Qué es | Tamaño | ¿Hace falta? |
|---|---|---|---|
| `games/Dreamcast/boot0.rom` | la BIOS de tu consola (el volcado que suele llamarse `dc_boot.bin`, con otro nombre) | 2 MB (2.097.152 bytes) | sí: sin ella el core no arranca |
| `games/Dreamcast/boot1.rom` | la flash de tu consola (el volcado que suele llamarse `dc_flash.bin`, con otro nombre) | 128 KB (131.072 bytes) | sí: la BIOS la necesita |
| `games/Dreamcast/boot1.vhd` | otra copia de esa misma flash, con este nombre: el core guarda en ella la fecha, el idioma y los ajustes | 128 KB | no, pero sin ella no se guarda lo que la BIOS cambie en la flash |

**Lo que viene en el release:** `boot2.vhd`, un VMU vacío y formateado (128 KB). Va en `games/Dreamcast/boot2.vhd` y solo la primera vez: después guarda tus partidas. Sin él, los juegos dicen que no hay VMU.

**Tus discos:** imágenes de GD-ROM en formato **GDI** (el `.gdi` con sus pistas `trackNN` en la misma carpeta) o **CHD**, en cualquier carpeta dentro de `games/Dreamcast/`, y se cargan con "Load disc" en el OSD. **No sirven todavía:** CDI, ni un CDI pasado a CHD.


**Por qué va `boot2.vhd`:** el core solo pone el VMU en el mando A si encuentra `games/Dreamcast/boot2.vhd` en la SD;
sin ese archivo los juegos dicen que no hay VMU y no guardan (`present` de `rtl/dc_vmu_sd.sv`, que sube al
montarse la imagen). Main_MiSTer no crea el archivo, así que va uno vacío y formateado en el release. Se copia **solo la primera vez**: después ese archivo es la tarjeta de memoria y
tiene las partidas; copiarlo otra vez encima las borra.

## Qué funciona (probado en la placa)

Lo de la v0.3 (`docs/release-v0.3.md`). Con esta compilación, en la placa del dueño (2026-12-31): Crazy Taxi arranca,
juega, y la partida guardada en el VMU "sigue ahí luego de reiniciar".

En Crazy Taxi, un coche puede verse medio transparente al acercarse mucho; falta confirmar si es un efecto del juego. El
dueño lo vio en la partida, al acercarse demasiado a otro taxi, igual en la v0.3 y en esta (`docs/compatibilidad.md`).

## Fallos conocidos

- Los juegos 3D van más lentos que en la consola: a ojo del dueño, del 50 al 90 % según el juego. En la placa, con la
  versión para medir (`claude/medir`, sin la raíz), la demostración de Crazy Taxi sale a unas 22 imágenes por segundo y
  el renderizador está ocupado la mitad del tiempo: lo que frena es la CPU.
- El resto, como en la v0.3: el VMU no muestra su pantalla y solo el mando A tiene VMU; sin discos CDI, sin escalador
  HDMI ni 31 kHz; el SH-4 sin FPU de doble precisión.

## Instalar

Cada bloque tiene un solo comando, para copiar y pegar en una ventana de `cmd` de Windows, en orden. La SD del MiSTer
es la unidad `F:` (si Windows le dio otra letra, se cambia la `F`), y los archivos del release están en Descargas.
Quien ya tiene la v0.3 solo necesita los pasos 5 a 7.

1. MiSTer (DE10-Nano) con módulo de SDRAM. En `games/Dreamcast/` de la SD: `boot0.rom` (tu BIOS), `boot1.rom` (tu
   flash) y una copia de la flash como `boot1.vhd`.

2. Guardar el programa MiSTer oficial, solo si no se hizo con la v0.1 o la v0.3:

   ```
   copy F:\MiSTer F:\MiSTer.oficial
   ```

3. Poner el programa MiSTer del release (si ya está el de la v0.1 o la v0.3, es el mismo y se puede saltar):

   ```
   copy /y %USERPROFILE%\Downloads\MiSTer F:\MiSTer
   ```

4. Comprobar su suma. Tiene que dar d9c60e9161b9f43ab8c41a7f0b655ddf39b836e5f38bfa7fdae18f826d953417:

   ```
   certutil -hashfile F:\MiSTer SHA256
   ```

5. Quitar el `.rbf` de Dreamcast que haya, para que no salgan dos en el menú (si no hay, Windows dice que no lo
   encuentra y no pasa nada). Primero el de nombre sin fecha:

   ```
   del F:\_Console\Dreamcast.rbf
   ```

6. Luego los fechados:

   ```
   del F:\_Console\Dreamcast_2*.rbf
   ```

7. Poner el del release:

   ```
   copy /y %USERPROFILE%\Downloads\Dreamcast_20270101.rbf F:\_Console\Dreamcast_20270101.rbf
   ```

8. Solo la primera vez, si no hay ya un `boot2.vhd` (copiarlo encima borra las partidas):

   ```
   copy %USERPROFILE%\Downloads\boot2.vhd F:\games\Dreamcast\boot2.vhd
   ```

9. Comprobar su suma, solo esa primera vez. Tiene que dar
   9e156552362b6221dd78d58b72bd4b98e3a10293c2616012faea41acd1eec7c3:

   ```
   certutil -hashfile F:\games\Dreamcast\boot2.vhd SHA256
   ```

Para jugar: cargar el core, en el OSD "Load disc" y el `.gdi` o `.chd`, y luego "Juego" en el menú de la BIOS (o
"Reset" en el OSD).

**update_all (o downloader) vuelve a poner el programa oficial y quita el soporte de discos.** Tras actualizar se
repiten los pasos 3 y 4.

## Volver atrás

1. El programa oficial:

   ```
   copy /y F:\MiSTer.oficial F:\MiSTer
   ```

2. Quitar el `.rbf` de Dreamcast:

   ```
   del F:\_Console\Dreamcast_2*.rbf
   ```

`boot2.vhd` puede quedarse: guarda las partidas para la próxima vez. Para volver a la v0.3, se pone otra vez su
`Dreamcast_20261231.rbf` en `_Console`.

## Publicarlo en GitHub (lo hace el dueño, en la web)

1. Unir a `main` el pull request de `claude/fsqrt-raiz` con "Create a merge commit" (así 6cdde9a queda en la historia
   de `main`).
2. En github.com/K470r/DreamCast-MiSTer, Releases, "Draft a new release".
3. "Choose a tag": escribir `v0.4` y "Create new tag on publish", con `main` como destino.
4. Título: `v0.4 (versión de prueba)`. En la descripción, pegar `notas-release-v0.4.md`.
5. Subir los cuatro archivos: `Dreamcast_20270101.rbf`, `MiSTer`, `boot2.vhd` y `SHA256SUMS.txt`.
6. Marcar "Set as a pre-release" y quitar "Set as the latest release". Publicar.

## Licencia

GPL-3.0 (el SH-4 derivado de HS3: BSD-2). Las fuentes de cada binario son las de arriba, en este repositorio y en
github.com/MiSTer-devel/Main_MiSTer (GPL-3).

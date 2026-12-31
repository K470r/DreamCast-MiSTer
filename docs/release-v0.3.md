# Release v0.3 (versión de prueba, 2026-12-31)

El segundo release del core (la v0.2 no se publicó: cupo pero no cumplió los tiempos). Es la rama `claude/v0.3-tiempos`
compilada en la semilla 5, la primera desde la v0.1 que cumple todos los tiempos. Es una versión de prueba
(prerelease). Lo publica el dueño en GitHub (Releases): desde la sesión de Claude GitHub no deja crear releases.

## Qué trae frente a la v0.1

- **"Juego" (Play) desde el menú de la BIOS** con el disco cargado: entra al juego. En la v0.1 volvía al menú y había
  que usar "Reset" (`docs/ESTADO.md`, "El fallo de "Juego" con el disco metido en el menú").
- **El VMU del mando A**, con sus 128 KB guardados en la SD como `games/Dreamcast/boot2.vhd` (`docs/fase3-vmu.md`). El
  release trae uno vacío y formateado.
- La pantalla de licencia de SEGA con su color (en la v0.1 salía gris).
- El ahorro del texturizador (tex-d) y los arreglos de tiempos de la v0.3 y de `claude/v0.3-tiempos` (`docs/ESTADO.md`):
  no quitan funciones ni cambian relojes. En el simulador, la v0.3 con los arreglos da la misma máquina, reloj por
  reloj, que sin ellos.
- Sin la opción del OSD "MiSTer time to flash" (el dueño eligió quitarla para que cupiera): la fecha se pone una vez
  en la BIOS y se guarda en `boot1.vhd`, como en la v0.1. El reloj sigue tomando la hora del MiSTer.

## Archivos

| Archivo | SHA-256 | De dónde sale |
|---|---|---|
| `Dreamcast_20261231.rbf` | 97013c27b71a8e735fa111ea02e8ecf64d3686b5566064d1c373d9a2614d4114 | Commit fbb0682 (rama `claude/v0.3-tiempos`; lo que va a `main` tiene la misma lógica, solo cambia la documentación), Quartus Prime Lite 17.0.2, semilla 5 del Fitter (`tools\timing\semillas.bat`): setup sistema +0,086 ns, CPU +0,253 ns; hold, recovery, removal y ancho de pulso cumplen (`docs/ESTADO.md`). La suma es la del archivo `output_files\semilla_5\Dreamcast.rbf` de esa compilación (la sacó el dueño con `certutil`). La fecha del nombre es la que muestra el menú de MiSTer. |
| `MiSTer` | d9c60e9161b9f43ab8c41a7f0b655ddf39b836e5f38bfa7fdae18f826d953417 | El mismo de la v0.1: Main_MiSTer 8b6dfa4 (github.com/MiSTer-devel/Main_MiSTer) con el soporte de Dreamcast de `hps/main_mister/` tal como estaba en la etiqueta `v0.1`, compilado con el compilador oficial de ARM 10.2-2020.11 (`hps/main_mister/README.md`). Lee los discos GDI y CHD y monta `boot2.vhd`. Después de la v0.1 las fuentes ganaron un registro de lecturas del disco (`logs/dreamcast_disc.log`) que este binario no tiene. |
| `boot2.vhd` | 9e156552362b6221dd78d58b72bd4b98e3a10293c2616012faea41acd1eec7c3 | Un VMU vacío y formateado de 128 KB (200 bloques libres), hecho con `tools/vmu_blank.py` de este repositorio, que lo arma con el formato público del sistema de archivos del VMU. No trae nada de la consola. |
| `SHA256SUMS.txt` | | las tres sumas de arriba |

No hay BIOS, flash ni juegos en el release: cada quien pone los suyos.

## Lo que pone cada usuario (no viene en el release)

Nada de esto va en el release ni en el repositorio: la BIOS y la flash salen de **tu propia consola**, y los discos son tus propios volcados. Todo va en la carpeta `games/Dreamcast/` de la SD del MiSTer.

| Archivo en la SD | Qué es | Tamaño | ¿Hace falta? |
|---|---|---|---|
| `games/Dreamcast/boot0.rom` | la BIOS de tu consola (el volcado que suele llamarse `dc_boot.bin`, con otro nombre) | 2 MB (2.097.152 bytes) | sí: sin ella el core no arranca |
| `games/Dreamcast/boot1.rom` | la flash de tu consola (el volcado que suele llamarse `dc_flash.bin`, con otro nombre) | 128 KB (131.072 bytes) | sí: la BIOS la necesita |
| `games/Dreamcast/boot1.vhd` | otra copia de esa misma flash, con este nombre: el core guarda en ella la fecha, el idioma y los ajustes | 128 KB | no, pero sin ella no se guarda nada y la BIOS pide la fecha en cada arranque |

**Lo que viene en el release:** `boot2.vhd`, un VMU vacío y formateado (128 KB). Va en `games/Dreamcast/boot2.vhd` y solo la primera vez: después guarda tus partidas. Sin él, los juegos dicen que no hay VMU.

**Tus discos:** imágenes de GD-ROM en formato **GDI** (el `.gdi` con sus pistas `trackNN` en la misma carpeta) o **CHD**, en cualquier carpeta dentro de `games/Dreamcast/`, y se cargan con "Load disc" en el OSD. **No sirven todavía:** CDI, ni un CDI pasado a CHD.


**Por qué va `boot2.vhd`:** el core solo pone el VMU en el mando A si encuentra `games/Dreamcast/boot2.vhd` en la SD;
sin ese archivo los juegos dicen que no hay VMU y no guardan (`present` de `rtl/dc_vmu_sd.sv`, que sube al
montarse la imagen). Main_MiSTer no crea el archivo, así que va uno vacío y formateado en el release. Se copia **solo la primera vez**: después ese archivo es la tarjeta de memoria y
tiene las partidas; copiarlo otra vez encima las borra.

## Qué funciona (probado en la placa)

Lo de la v0.1 (la BIOS con su animación, música, fecha y menú; discos GDI y CHD; salida directa o a un CRT de 15 kHz
por SCART), y con el código de la v0.3, en la placa del dueño:

- Semilla 2 de `claude/v0.3`, de prueba (2026-12-30): "funciona muy bien la VMU y el disc, carga el juego desde el menú
  de la bios luego de haberlo seleccionado". Crazy Taxi guardó su partida en el VMU (23 bloques) y el archivo siguió
  ahí tras Reset, salir al menú de MiSTer y volver a cargar el core.
- Semilla 5 de `claude/v0.3-tiempos`, la de este release (2026-12-31): "va funcionando muy bien" (el dueño, mientras la
  probaba).

Juegos que arrancan y se ven bien: Yukawa Treasure Hunt, Power Stone, Marvel vs. Capcom 2, Crazy Taxi y Virtua Tennis
(`docs/compatibilidad.md`).

## Fallos conocidos

- Los juegos 3D van más lentos que en la consola: a ojo del dueño, del 50 al 90 % según el juego; los menús casi a
  velocidad normal. En el simulador, la primera pelea de Power Stone sale a 30 imágenes por segundo: la CPU trabaja unos
  26 ms por imagen y el renderizador tarda unos 20, los dos más de un campo (16,7 ms). Subir el reloj de la CPU en el
  OSD (90 o 101 MHz) ayuda poco y no está comprobado; a 115,7 MHz Virtua Tennis se rompe.
- El VMU no muestra su pantalla. Solo el mando A tiene VMU.
- Sin discos CDI. Sin escalador HDMI ni 31 kHz. La información de video del menú de MiSTer sale vacía (se quitó para
  que el core quepa). El icono del mando se ve raro en el menú.
- El SH-4 no tiene FPU de doble precisión; juegos que necesiten video YUV, sombras o la MMU no van todavía.

## Instalar

Cada bloque tiene un solo comando, para copiar y pegar en una ventana de `cmd` de Windows, en orden. La SD del MiSTer
es la unidad `E:` (si Windows le dio otra letra, se cambia la `E`), y los archivos del release están en Descargas.

1. MiSTer (DE10-Nano) con módulo de SDRAM. En `games/Dreamcast/` de la SD: `boot0.rom` (tu BIOS), `boot1.rom` (tu
   flash) y una copia de la flash como `boot1.vhd`.

2. Guardar el programa MiSTer oficial, solo si no se hizo con la v0.1:

   ```
   copy E:\MiSTer E:\MiSTer.oficial
   ```

3. Poner el programa MiSTer del release (si ya está el de la v0.1, es el mismo y se puede saltar):

   ```
   copy /y %USERPROFILE%\Downloads\MiSTer E:\MiSTer
   ```

4. Comprobar su suma. Tiene que dar d9c60e9161b9f43ab8c41a7f0b655ddf39b836e5f38bfa7fdae18f826d953417:

   ```
   certutil -hashfile E:\MiSTer SHA256
   ```

5. Quitar el `.rbf` de Dreamcast que haya, para que no salgan dos en el menú (si no hay, Windows dice que no lo
   encuentra y no pasa nada). Primero el de nombre sin fecha:

   ```
   del E:\_Console\Dreamcast.rbf
   ```

6. Luego los fechados:

   ```
   del E:\_Console\Dreamcast_2*.rbf
   ```

7. Poner el del release:

   ```
   copy /y %USERPROFILE%\Downloads\Dreamcast_20261231.rbf E:\_Console\Dreamcast_20261231.rbf
   ```

8. Solo la primera vez, si no hay ya un `boot2.vhd` (copiarlo encima borra las partidas):

   ```
   copy %USERPROFILE%\Downloads\boot2.vhd E:\games\Dreamcast\boot2.vhd
   ```

9. Comprobar su suma, solo esa primera vez. Tiene que dar
   9e156552362b6221dd78d58b72bd4b98e3a10293c2616012faea41acd1eec7c3:

   ```
   certutil -hashfile E:\games\Dreamcast\boot2.vhd SHA256
   ```

Para jugar: cargar el core, en el OSD "Load disc" y el `.gdi` o `.chd`, y luego "Juego" en el menú de la BIOS (o
"Reset" en el OSD). Si las partidas salen con la hora corrida, el MiSTer está en UTC: `docs/instalar.md`, "La hora".

**update_all (o downloader) vuelve a poner el programa oficial y quita el soporte de discos.** Tras actualizar se
repiten los pasos 3 y 4.

## Volver atrás

1. El programa oficial:

   ```
   copy /y E:\MiSTer.oficial E:\MiSTer
   ```

2. Quitar el `.rbf` de Dreamcast:

   ```
   del E:\_Console\Dreamcast_2*.rbf
   ```

`boot2.vhd` puede quedarse: guarda las partidas para la próxima vez.

## Publicarlo en GitHub (lo hace el dueño, en la web)

1. Unir a `main` el pull request de `claude/v0.3-tiempos` con "Create a merge commit" (así fbb0682 queda en la
   historia de `main`).
2. En github.com/K470r/DreamCast-MiSTer, Releases, "Draft a new release".
3. "Choose a tag": escribir `v0.3` y "Create new tag on publish", con `main` como destino.
4. Título: `v0.3 (versión de prueba)`. En la descripción, pegar `notas-release-v0.3.md`.
5. Subir los cuatro archivos: `Dreamcast_20261231.rbf`, `MiSTer`, `boot2.vhd` y `SHA256SUMS.txt`.
6. Marcar "Set as a pre-release" y quitar "Set as the latest release". Publicar.

## Licencia

GPL-3.0 (el SH-4 derivado de HS3: BSD-2). Las fuentes de cada binario son las de arriba, en este repositorio y en
github.com/MiSTer-devel/Main_MiSTer (GPL-3).

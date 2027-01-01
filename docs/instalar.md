# Instalar la fase 2 en el MiSTer (disco de prueba)

> **Para instalar el release v0.3** (con el VMU y "Juego" desde el menú), los pasos están en
> [`docs/release-v0.3.md`](release-v0.3.md). Esta guía es la de la fase 2 (2026-12-25) y queda como registro; "La hora"
> sirve igual.

Guía para cuando una compilación de la fase 2 cabe y cumple los tiempos (todas las holguras en 0 o más en
`semillas.txt`). Cada bloque de código tiene un solo comando, para copiarlo y pegarlo en una ventana de `cmd` de
Windows, en orden. Está escrita para la versión que cupo y cumplió los tiempos: `claude/fase2-sin-videocalc` (036fe39), compilada en
`C:\dc-recorte`, semilla 3 (CPU +0,051 ns, sistema +0,159 ns; ver `docs/ESTADO.md`, "La fase 2 cabe").

## Lo que hace falta

- El `.rbf` de la semilla 3: `C:\dc-recorte\output_files\semilla_3\Dreamcast.rbf`.
- El programa MiSTer con el soporte de discos: `dreamcast-fpga/main_mister/MiSTer` de la carpeta del proyecto, SHA-256
  d9c60e9161b9f43ab8c41a7f0b655ddf39b836e5f38bfa7fdae18f826d953417 (ver `hps/main_mister/README.md`). Se compiló el
  2026-12-24 de las mismas fuentes que tienen 9c7544c y 036fe39: `hps/` y `Dreamcast.sv` (la entrada "Load disc") no cambiaron
  desde entonces (comprobado el 2026-12-25 contra el árbol de compilación).
- La BIOS y la flash que ya están en la SD: `games/Dreamcast/boot0.rom`, `boot1.rom` y `boot1.vhd`.
- El disco de prueba: el zip de Yukawa Treasure Hunt (`disc.gdi` y cuatro pistas). Ni la BIOS ni el disco van a git.

En los pasos la SD del MiSTer es la unidad `F:` del PC (la del dueño desde el 2026-12-31; antes era `E:`). Si Windows le dio otra letra, se cambia la `F` en cada comando.
Se supone que el programa MiSTer y el zip están en la carpeta Descargas.

## Instalar

1. Apagar el MiSTer, sacar la SD y ponerla en el PC.
2. Crear en el PC una carpeta para lo que se cambia:

   ```
   mkdir C:\respaldo-mister
   ```

3. Guardar en la SD una copia del programa MiSTer oficial (la que sirve para volver):

   ```
   copy F:\MiSTer F:\MiSTer.oficial
   ```

4. Pasar el `.rbf` de Dreamcast que hay ahora (el de 8bf4eea, el que funciona) a la carpeta de respaldo. Si está en otra
   carpeta de la SD que `_Console`, se usa esa:

   ```
   move F:\_Console\Dreamcast*.rbf C:\respaldo-mister\
   ```

5. Poner el programa MiSTer nuevo:

   ```
   copy /y %USERPROFILE%\Downloads\MiSTer F:\MiSTer
   ```

6. Comprobar su suma. Tiene que dar `d9c60e9161b9f43ab8c41a7f0b655ddf39b836e5f38bfa7fdae18f826d953417`; si da otra,
   volver a copiarlo:

   ```
   certutil -hashfile F:\MiSTer SHA256
   ```

7. Poner el `.rbf` nuevo, el de la semilla 3:
   MiSTer muestra en su menú la fecha que lleva el nombre del archivo (`_AAAAMMDD`): el `.rbf` va con la fecha del día
   en que se compiló (la semilla 3 de esta guía, el 2026-12-25). En el paso 4 ya salió el anterior, así que no quedan
   dos en el menú. Con cada versión nueva: primero se borra el `.rbf` de Dreamcast que haya y luego se copia el nuevo
   con su fecha (los pasos están en la guía de cada versión, `docs/probar-v0.3.md`).

   ```
   copy C:\dc-recorte\output_files\semilla_3\Dreamcast.rbf F:\_Console\Dreamcast_20261225.rbf
   ```

8. Ver que la BIOS sigue en su lugar. Tienen que salir `boot0.rom`, `boot1.rom` y `boot1.vhd`:

   ```
   dir F:\games\Dreamcast
   ```

9. Crear la carpeta del disco:

   ```
   mkdir F:\games\Dreamcast\Yukawa
   ```

10. Sacar el disco del zip en esa carpeta:

    ```
    tar -xf "%USERPROFILE%\Downloads\Yukawa_Treasure_Hunt_Max_VMU_Score_English_v1.0.zip" -C F:\games\Dreamcast\Yukawa
    ```

11. Ver que quedaron los cinco archivos (`disc.gdi`, `track01.iso`, `track02.raw`, `track03.iso`, `track04.iso`):

    ```
    dir F:\games\Dreamcast\Yukawa
    ```

12. Sacar la SD con "Expulsar" en Windows, ponerla en el MiSTer y encenderlo. Los demás cores siguen igual: el soporte
    nuevo solo actúa con el core Dreamcast.

## Cargar el disco

1. Cargar el core Dreamcast desde el menú de MiSTer. Sale el logo y luego el menú de la consola, como antes.
2. Abrir el OSD (F12 o el botón del mando), elegir "Load disc" y en `Yukawa` el archivo `disc.gdi`.
3. El lector "gira" un segundo. Elegir enseguida "Reset" en el OSD: el juego arranca desde el principio. Por ahora no
   se arranca con "Juego" (Play) en el menú de la BIOS: con el disco metido así vuelve al menú tras unos segundos en
   negro (en estudio, `docs/ESTADO.md`, "Primer juego en la placa"). Con "Load disc" y luego "Reset" entra directo,
   probado en la placa el 2026-12-25.

Lo que se espera, según el simulador: el logo con su animación, la lectura del disco, la pantalla de licencia de SEGA
(en esta compilación sale gris: el arreglo está en la rama `claude/licencia`, que aún no entra), "Presented by SEGA" y
la pantalla de título del juego, unos 20 segundos después del reset. La música de la pista de audio (`track02.raw`) va
por el audio de CD. Todavía no hay VMU en esta compilación (rama `claude/vmu`), así que no se guarda la partida.
Esta versión no lleva la medida de video para el menú de MiSTer (`MISTER_NO_VIDEO_CALC`): la información de video
de Main_MiSTer sale vacía; el video en la pantalla no cambia.

## La hora

El core toma la fecha y la hora locales que le manda el programa MiSTer, y con ellas la BIOS pone la hora a las
partidas guardadas. Si salen corridas (por ejemplo 5 horas adelante en Colombia), el MiSTer está en UTC. Se arregla en
el MiSTer, no en el core, y luego se reinicia el MiSTer. Una de dos:

1. En el menú Scripts, `timezone.sh` si está instalado (adivina la zona por internet: revisar que quede bien).
2. Por consola o SSH del MiSTer, con la zona de cada uno (este ejemplo es Bogotá):

```
cp /usr/share/zoneinfo/America/Bogota /media/fat/linux/timezone
```

Los archivos ya guardados conservan su hora; los nuevos salen con la correcta.

## Volver atrás

Con la SD en el PC, otra vez como la unidad `F:`:

1. Poner el programa MiSTer oficial:

   ```
   copy /y F:\MiSTer.oficial F:\MiSTer
   ```

2. Quitar el `.rbf` de la fase 2:

   ```
   del F:\_Console\Dreamcast_2*.rbf
   ```

3. Devolver el `.rbf` anterior:

   ```
   move C:\respaldo-mister\Dreamcast*.rbf F:\_Console\
   ```

El disco puede quedarse en `games/Dreamcast/Yukawa`: el core anterior no lo usa. El actualizador de MiSTer (update_all o
downloader) también pone el programa oficial; tras actualizar hay que repetir los pasos 5 y 6 de "Instalar".

# Compilar y probar la versión 0.2 (rama `claude/v0.2`)

Qué trae frente a la v0.1 (036fe39): el arreglo de "Juego" con el disco metido en el menú (`docs/ESTADO.md`, "El
fallo de "Juego" con el disco metido en el menú"), la licencia de SEGA con su color, el ahorro del texturizador (la
variante tex-d en `Dreamcast.qsf`) y el VMU del mando A guardado en la SD (`docs/fase3-vmu.md`). El programa MiSTer no
cambia: sigue el de la v0.1 (SHA-256 d9c60e91...).

Cada bloque de código tiene un solo comando, para copiar y pegar en una ventana de `cmd` de Windows, en orden.

## Compilar una semilla

Primero una sola semilla, la 3 (unos 40 minutos de ajuste tras la síntesis).

1. Bajar la rama a una carpeta nueva:

   ```
   git clone -b claude/v0.2 https://github.com/K470r/DreamCast-MiSTer C:\dc-v02
   ```

2. Entrar en ella:

   ```
   cd /d C:\dc-v02
   ```

3. Compilar la semilla 3:

   ```
   tools\timing\semillas.bat "C:\intelFPGA_lite\17.0\quartus\bin64" 3
   ```

4. Al terminar, subir `C:\dc-v02\output_files\semillas.txt` y `C:\dc-v02\output_files\Dreamcast.fit.summary`. Si el
   ajuste falla por espacio (Error 170012, "Fitter requires ... LABs"), subir `C:\dc-v02\output_files\Dreamcast.fit.rpt`.

Se puede usar en la placa si en `semillas.txt` todas las holguras de la semilla 3 son 0 o más.

## Instalar

Como en `docs/instalar.md`, con estos cambios (la SD como la unidad `E:`):

1. El `.rbf` nuevo en lugar del de la v0.1. MiSTer muestra en su menú la fecha que lleva el nombre del archivo
   (`_AAAAMMDD`), así que el `.rbf` va con la fecha del día en que se compiló; en el ejemplo, 20261230. Primero se quitan los `.rbf` de Dreamcast que haya (si no hay
   alguno, Windows dice que no lo encuentra y no pasa nada), para que no salgan dos en el menú:

   ```
   del E:\_Console\Dreamcast.rbf
   ```

   ```
   del E:\_Console\Dreamcast_2*.rbf
   ```

   Y luego el nuevo:

   ```
   copy /y C:\dc-v02\output_files\semilla_3\Dreamcast.rbf E:\_Console\Dreamcast_20261230.rbf
   ```

2. El VMU vacío y formateado, `dreamcast-fpga/vmu/boot2.vhd` de la carpeta del proyecto (SHA-256
   9e156552362b6221dd78d58b72bd4b98e3a10293c2616012faea41acd1eec7c3), bajado a Descargas, a su lugar en la SD. Solo la
   primera vez: después ese archivo es la tarjeta de memoria y guarda las partidas.

   ```
   copy %USERPROFILE%\Downloads\boot2.vhd E:\games\Dreamcast\boot2.vhd
   ```

3. Comprobar su suma, solo la primera vez:

   ```
   certutil -hashfile E:\games\Dreamcast\boot2.vhd SHA256
   ```

## Qué probar en la placa

1. **El VMU:** en el menú de la BIOS, "File" (Archivo) muestra un VMU en A-1 con 200 bloques libres. Sin `boot2.vhd`
   en la SD no hay VMU.
2. **"Juego" con el disco metido en el menú:** con el menú abierto, "Load disc" con `Yukawa\disc.gdi` y luego "Juego"
   (Play) en el menú, sin Reset. Tiene que salir la licencia de SEGA y el juego. En el simulador así es (campos 1390 y
   1410 de la corrida j1).
3. **"Load disc" y luego "Reset":** como en la v0.1, debe seguir entrando directo.
4. **El guardado:** jugar una partida de Yukawa hasta que guarde el puntaje en el VMU. Volver al menú (Reset), entrar
   en "File": debe verse el archivo del juego en A-1. Luego apagar el MiSTer, encender, cargar el core y mirar "File"
   otra vez: el archivo tiene que seguir ahí. El core escribe la SD 3,3 s después de la última escritura del VMU o al
   abrir el OSD, así que antes de apagar conviene esperar unos segundos o abrir el OSD.
5. **La licencia:** en color (azul sobre gris), no gris entero.

Pendiente del VMU: su pantalla (los juegos le mandan la imagen, no se muestra) y su reloj, que da una fecha fija.

## Volver atrás

Quitar el `.rbf` nuevo y poner otra vez el de la v0.1 (con la fecha de su compilación, 2026-12-25):

```
del E:\_Console\Dreamcast_2*.rbf
```

```
copy /y C:\dc-recorte\output_files\semilla_3\Dreamcast.rbf E:\_Console\Dreamcast_20261225.rbf
```

`boot2.vhd` puede quedarse: la v0.1 no lo usa.

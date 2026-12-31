# Compilar y probar la versión 0.3 (rama `claude/v0.3`)

Qué trae frente a la v0.2 (`docs/probar-v0.2.md`, que cupo pero no cumplió los tiempos): la multiplicación de las
texturas con paso de fila en un reloj propio (`rtl/aw2d_tex.sv`, etapa F0b), y sin la opción del OSD "MiSTer time to
flash" (el dueño eligió quitarla; la fecha se pone una vez en la BIOS y se guarda en `boot1.vhd`). Lo demás es lo de la
v0.2: el arreglo de "Juego" con el disco metido en el menú, la licencia de SEGA en color, el ahorro del texturizador
(tex-d) y el VMU del mando A guardado en la SD (`docs/fase3-vmu.md`). El programa MiSTer no cambia: sigue el de la v0.1
(SHA-256 d9c60e91...). Detalle en `docs/ESTADO.md`, "La v0.3".

Cada bloque de código tiene un solo comando, para copiar y pegar en una ventana de `cmd` de Windows, en orden.

## Compilar una semilla

Primero una sola semilla, la 3 (unos 40 minutos de ajuste tras la síntesis).

1. Bajar la rama a una carpeta nueva:

   ```
   git clone -b claude/v0.3 https://github.com/K470r/DreamCast-MiSTer C:\dc-v03
   ```

2. Entrar en ella:

   ```
   cd /d C:\dc-v03
   ```

3. Compilar la semilla 3:

   ```
   tools\timing\semillas.bat "C:\intelFPGA_lite\17.0\quartus\bin64" 3
   ```

4. Al terminar, subir `C:\dc-v03\output_files\semillas.txt` y `C:\dc-v03\output_files\Dreamcast.fit.summary`. Si el
   ajuste falla por espacio (Error 170012, "Fitter requires ... LABs"), subir `C:\dc-v03\output_files\Dreamcast.fit.rpt`.
5. Si alguna holgura sale negativa, las rutas, en la misma carpeta:

   ```
   C:\intelFPGA_lite\17.0\quartus\bin64\quartus_sta -t tools\timing\rutas.tcl
   ```

   y subir los `sys_*.txt` y `cpu_*.txt` de `C:\dc-v03\output_files`.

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
   copy /y C:\dc-v03\output_files\semilla_3\Dreamcast.rbf E:\_Console\Dreamcast_20261230.rbf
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
6. **La fecha:** la opción "MiSTer time to flash" ya no está en el OSD. Con `boot1.vhd` en la SD, la BIOS no pide la
   fecha (ya se puso con la v0.1); sin él la pide en cada arranque, como antes con la opción apagada.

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

## Si ninguna semilla de la v0.3 cumple: la rama `claude/v0.3-tiempos`

Ninguna de las cuatro semillas de la v0.3 cumplió los dos relojes (`docs/ESTADO.md`). Esta rama es la v0.3 con tres
arreglos exactos de las rutas que fallaron en las semillas 3 y 4 (`docs/ESTADO.md`, "Rama `claude/v0.3-tiempos`" y
"Las rutas del sistema de la semilla 4"): no quitan ninguna función ni cambian ningún reloj. En el simulador da la
misma máquina reloj por reloj que la v0.3, también con el VMU cargado de la SD, y el borrado de un archivo del VMU
desde la BIOS queda bien guardado en la imagen de la SD. Se compila en otra carpeta, con las cuatro semillas (unas
cuatro horas):

1. Bajar la rama:

   ```
   git clone -b claude/v0.3-tiempos https://github.com/K470r/DreamCast-MiSTer C:\dc-v03t
   ```

   Si `C:\dc-v03t` ya existe de antes, en su lugar se pone al día:

   ```
   git -C C:\dc-v03t pull
   ```

2. Entrar en ella:

   ```
   cd /d C:\dc-v03t
   ```

3. Compilar las cuatro semillas:

   ```
   tools\timing\semillas.bat "C:\intelFPGA_lite\17.0\quartus\bin64" 1 2 3 4
   ```

Y subir `C:\dc-v03t\output_files\semillas.txt`. Sirve una semilla con todas sus holguras en 0 o más. Si ninguna
cumple, las rutas de la que quede más cerca (con esa semilla compilada la última, o volviendo a compilarla sola):

```
C:\intelFPGA_lite\17.0\quartus\bin64\quartus_sta -t tools\timing\rutas.tcl
```

y subir los archivos `sys_*` y `cpu_*` que deja. Para instalar la que cumpla, lo de arriba con `C:\dc-v03t` en lugar de
`C:\dc-v03` y el número de esa semilla en lugar del 3.

**Resultado (2026-12-31): la semilla 5 cumple todos los tiempos** (sistema +0,086 ns, CPU +0,253 ns; las ocho
semillas en `docs/ESTADO.md`). Es la que se instala, en lugar de la semilla 2 de la v0.3. Primero se quitan los `.rbf`
de Dreamcast que haya (si no hay alguno, Windows dice que no lo encuentra y no pasa nada):

1. El de la v0.1, si quedó:

   ```
   del E:\_Console\Dreamcast.rbf
   ```

2. Los fechados, como el de la semilla 2:

   ```
   del E:\_Console\Dreamcast_2*.rbf
   ```

3. La semilla 5, con la fecha en el nombre:

   ```
   copy /y C:\dc-v03t\output_files\semilla_5\Dreamcast.rbf E:\_Console\Dreamcast_20261231.rbf
   ```

`boot2.vhd` (el VMU) y lo demás de la SD se quedan como están: hace lo mismo que la semilla 2 (los tres arreglos de esta rama son lógica equivalente, `docs/ESTADO.md`).
Falta probarla en la placa.

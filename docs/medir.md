# La versión para medir la velocidad (rama `claude/medir`)

Una compilación aparte, solo para medir qué frena a cada juego en la placa: la CPU, la memoria o el dibujo. No
reemplaza la versión normal: se instala con otro nombre de archivo al lado de ella. La pidió el dueño el 2026-12-29
("Primero Juego y VMU", y después medir), y el 2026-12-30 eligió qué quitar mientras se mide: el VMU.

Sale de `claude/v0.3-tiempos` y solo le suma dos macros en `Dreamcast.qsf`, `DC_MEDIR` y `DC_NO_VMU`, y dos módulos:
`rtl/dc_medir.sv` (cuenta) y `rtl/dc_medir_ovl.sv` (dibuja la línea de texto). Sin esos macros el RTL es el mismo que
el de la versión normal.

## Qué se ve

En el OSD, la opción "Medir velocidad" (bit `status[19]`, libre desde la v0.3). Encendida, abajo en la imagen sale una
línea de números, blanca sobre negro, que se pone al día unas tres veces por segundo:

```
IMG  30  DIB  88  MEM  25  TA  3  IPC  52
```

| En pantalla | Qué es | De dónde sale |
|---|---|---|
| IMG | imágenes nuevas por segundo (0 a 60 en NTSC) | los STARTRENDER que el renderizador toma (`holly_pvr` `snap_flip`), contados durante 60 campos |
| DIB | % del tiempo que el renderizador está dibujando | `holly_pvr` `snap_hold` (un dibujo en marcha), en relojes del sistema (81 MHz) |
| MEM | % del tiempo que un pedido de la CPU a la RAM principal espera | el bus de la CPU antes de la caché L2 (`aw_sys.sv` `CC`): un pedido no tomado, o una lectura sin su primer dato, como cuenta `AW_DBGWAIT` |
| TA | % del tiempo que un pedido de la CPU al TA espera (de 10000000 a 13FFFFFF, el envío de triángulos) | igual, por zona |
| IPC | instrucciones terminadas por cada 100 relojes de la CPU | `ret_valid` del SH-4 |

Cómo se lee:

- **IMG baja y DIB cerca de 100:** frena el dibujo (el renderizador no termina a tiempo).
- **DIB baja y MEM alta:** frena la memoria (la CPU pasa mucho tiempo esperando a la DDR3 o la SDRAM).
- **DIB baja y MEM baja:** frena el cálculo de la CPU (IPC dice cuánto rinde cada reloj).
- **TA alta:** la CPU espera para enviar triángulos (la cola del TA llena).

MEM y TA cuentan relojes con un pedido esperando: si la CPU tiene otro trabajo mientras una escritura espera en su cola,
el número puede pasar del tiempo que de verdad estuvo detenida. Sirve para comparar juegos y escenas entre sí. Los
porcentajes valen con cualquier reloj de la CPU del OSD (73,6, 90, 101 o 115,7 MHz), porque se cuentan en relojes de la
propia CPU. IMG cuenta 60 campos: en PAL (50 campos por segundo) serían imágenes por 1,2 s.

## Cómo cuenta

Sin dividir: cada medida cuenta durante una ventana de 100 × 2^19 relojes de su reloj (0,71 s con la CPU a 73,6 MHz,
0,65 s el sistema a 81 MHz), y el porcentaje es la cuenta corrida 19 bits. Cada cuenta se guarda como 19 bits bajos y
tres dígitos decimales (BCD) que suben cuando esos 19 bits se desbordan, así que el número sale ya en decimal. Las tres
medidas de la CPU se copian al reloj del sistema con un conmutador (los dos relojes son grupos asíncronos en
`Dreamcast.sdc`); los dígitos copiados no cambian durante toda una ventana. La letra (5 × 7 puntos, dígitos y diez
letras, hecha para este core) está en un M10K. El texto va en las líneas 224 a 231 de cada campo, 44 celdas de 12
píxeles desde el píxel 56.

## Sin el VMU

`DC_NO_VMU` deja fuera `dc_vmu_sd.sv` y pone en cero lo que unía el VMU con Maple y la SD. El mando A no tiene VMU, así
que los juegos dicen que no hay dónde guardar. La imagen 2 de `hps_io` queda declarada pero el core nunca le pide nada:
**`games/Dreamcast/boot2.vhd` no se lee, no se escribe ni se borra**, y las partidas guardadas siguen ahí para la versión
normal. La flash (`boot1.vhd`, la fecha) funciona igual que en la versión normal.

## Compilar e instalar

Una sola semilla, como cada vez que hay lógica nueva (la SD como la unidad `E:`):

1. Bajar la rama:

   ```
   git clone -b claude/medir https://github.com/K470r/DreamCast-MiSTer C:\dc-medir
   ```

2. Entrar en ella:

   ```
   cd /d C:\dc-medir
   ```

3. Compilar la semilla 3:

   ```
   tools\timing\semillas.bat "C:\intelFPGA_lite\17.0\quartus\bin64" 3
   ```

4. Subir `C:\dc-medir\output_files\semillas.txt` y `C:\dc-medir\output_files\Dreamcast.fit.summary` (cuánto
   ocupa y si cumple los tiempos).

5. Ponerla al lado de la versión normal, con otro nombre y la fecha de la compilación (MiSTer muestra
   `Dreamcast_medir` en el menú; la normal sigue como está):

   ```
   copy /y C:\dc-medir\output_files\semilla_3\Dreamcast.rbf E:\_Console\Dreamcast_medir_20261230.rbf
   ```

Las dos comparten `games/Dreamcast/` (el disco, `boot1.vhd`) y los ajustes del OSD. Para quitarla, se borra ese
archivo. Si la semilla no cumple los tiempos por poco, se puede probar igual, solo para medir: si algo se ve raro,
otra semilla.

## Pruebas en el simulador

`MEDIR=1 sim/dc/build.sh` hace el simulador de esta versión (`MEDIR=1 sim/dc/lint.sh` el lint). El banco dibuja la
misma línea sobre la imagen (las capturas la muestran) y `dcsim.cpp` hace la misma cuenta aparte con las sondas del
banco y la compara con los números del RTL al cerrar cada ventana ("medir CPU", "medir sistema", "medir imágenes", y al
final cuántas ventanas fueron distintas).

Resultado (2026-12-30, 552d377): el disco de prueba (Yukawa) arrancado 900 campos con un `boot2.vhd` montado: las 57
ventanas que cerraron dieron lo mismo en el RTL y en la cuenta aparte, también el largo de cada ventana (52.428.800
relojes). Lo que dijo la línea, por tramos: el logo de la BIOS IMG 41, DIB 13 a 33, IPC 53 a 68; la licencia y el
título del juego IMG 60 y 33 a 36, DIB 27 a 35, IPC 61 a 70; MEM y TA en 0 todo el tiempo (la CPU esperó a la RAM
menos del 1 % de sus relojes). La imagen del VMU quedó montada y el core no le pidió ningún sector. Lint con
`MEDIR=1` y `-Wall` de los dos módulos, sin avisos. Yosys estima `dc_medir` en unas 350 LUT de 6 entradas (los
sumadores de Quartus usan cadenas de acarreo, así que menos ALM) y `dc_medir_ovl` en unas 90 más la letra (en Quartus,
un M10K).

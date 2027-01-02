# La versión para medir la velocidad (ramas `claude/medir` y `claude/medir-fdiv`)

**La vigente es `claude/medir-fdiv` (2027-01-02):** el "después", con la división y la raíz nuevas y el fondo registrado del PowerVR. Cómo se compila está
al final, en "La versión para medir con la división y la raíz nuevas". `claude/medir` es el "antes", ya medido en la placa.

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

**El error de Quartus del 2026-12-31 y su arreglo.** La primera compilación del dueño (2dd4b99) paró en el análisis:
"Error (10028): Can't resolve multiple constant drivers for net "vsd_own"" (`Dreamcast.sv` líneas 415 y 297). El
bloque de `DC_NO_VMU` ponía `vsd_own` en 0, pero `vsd_own` no va hacia `aw_sys`: sale de él (es el aviso de que el
puerto de Maple está prestado, registrado en `aw_sys.sv`). Con dos manejadores Quartus no elabora. Se quitó esa línea:
sin pedido (`vsd_req` en 0) `aw_sys` ya la deja en 0, así que el core hace lo mismo. El banco del simulador
(`sim/dc/tb_dc_top.sv`) tenía el mismo descuido con `vsd_own`, `vsd_mark` y `vsd_mark_sec`, también salidas de
`aw_sys`, y también se quitaron.

Por qué el lint no lo vio: Verilator acepta dos manejadores continuos de una misma red sin avisar (los resuelve), y
el aviso que sí tiene, `MULTIDRIVEN`, es solo para procesos `always`. Desde ahora `sim/dc/lint.sh` saca el árbol
elaborado del nivel superior (`verilator --xml-only`, con los mismos macros) y `sim/dc/drivers.py` busca en cada
módulo las redes con más de un manejador: un `assign`, la salida de una instancia o un proceso que escribe la red
entera. Con el error puesto encuentra `vsd_own` y nada más; arreglado, 0 con `MEDIR=1` y 0 sin él.

**La compilación del arreglo (2026-12-31, el dueño, `C:\dc-medir`, semilla 3; por lo que se sabe, e8a1dbb):** compila
y coloca, así que el error 10028 quedó resuelto, pero no cumple tiempos: el sistema −0,368 ns (TNS −0,539) y la CPU
−0,208 (TNS −0,856); los otros relojes y el hold cumplen (hold mínimo +0,203). No llegó `Dreamcast.fit.summary`, así
que falta la ocupación. El informe está en la carpeta del proyecto, `quartus-2026-12-31-medir/semillas.txt`. No se
instala; lo que sigue es probar las semillas 1, 2, 4 y 5 en la misma carpeta (lo decide el dueño).

**Las semillas 5, 1, 2 y 4 (2026-12-31, el dueño):** ninguna cumple todo; los otros relojes y el hold cumplen en todas.

| Semilla | Sistema (ns, TNS) | CPU (ns, TNS) |
|---|---|---|
| 3 | −0,368 (−0,539) | −0,208 (−0,856) |
| 5 | +0,049 | −0,054 (−0,280) |
| 1 | +0,083 | −0,225 (−5,350) |
| 2 | −0,512 (−6,682) | −0,276 (−2,556) |
| 4 | −0,459 (−1,453) | +0,082 |

El `Dreamcast.fit.summary` de la última (la 4): 40.068 de 41.910 ALM (96 %), 39.718 registros, 534 de 553 bloques de
RAM (97 %), 93 de 112 DSP. Informes en la carpeta del proyecto, `quartus-2026-12-31-medir/semillas_3_5_1_2_4/`. La
mejor es la 5, que falla la CPU por 0,054 ns: se sugirió al dueño instalarla solo para medir
(`Dreamcast_medir_20261231.rbf`), con fotos de la línea en Crazy Taxi, Power Stone, Virtua Tennis y Marvel vs.
Capcom 2 a 73,6 MHz, y no publicarla hasta tener una que cumpla. Una CPU que no cumple por tan poco suele andar en la
placa, pero puede fallar con calor o en otra placa: los números que dé sirven para comparar, no como versión para
jugar.

## Compilar e instalar

Una sola semilla, como cada vez que hay lógica nueva (la SD como la unidad `F:`, la del dueño desde el 2026-12-31):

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
   copy /y C:\dc-medir\output_files\semilla_3\Dreamcast.rbf F:\_Console\Dreamcast_medir_20261230.rbf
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

**Tras un estado guardado** (`--restore`, desde 2026-12-31): el RTL sigue la ventana que llevaba al guardar y la
cuenta aparte empieza en 0, así que la primera ventana de cada medida queda a medias: el simulador la imprime como "a
medias (tras el estado guardado)" y no la compara. Antes salía como "DISTINTO" (siete veces en las corridas de los
juegos de abajo, siempre la primera tras cargar un estado, nunca otra); todas las demás ventanas dieron lo mismo.

## Los juegos del dueño en el simulador (2026-12-31)

Con los volcados de Crazy Taxi y Power Stone del dueño (solo en la carpeta del proyecto y en `/tmp`, nunca en git), la
versión para medir del simulador, el mando simulado (`--maple`, guiones con Start y A) y estados guardados cada pocos
cientos de campos. En el simulador el SH-4 va a 72 MHz (en la placa 73,6) y el sistema a 81. Cada campo tarda unos
8 s, así que llegar a la partida lleva horas: Power Stone pelea desde el campo 2160; de Crazy Taxi se midió la demostración
(abajo).

**Power Stone, la primera pelea (Falcon en el primer escenario), campos 2160 a 2370:**

| Ventana | IMG | DIB | MEM | TA | IPC |
|---|---|---|---|---|---|
| al empezar (campo 2160) | 49 | 50 a 59 | 6 a 7 | 0 | 59 a 61 |
| pelea (campos 2220 a 2370) | 30 a 33 | 51 a 65 | 7 a 8 | 0 | 57 |

- **Salen 30 imágenes por segundo**: una cada dos campos. El juego espera la vertical: si una imagen no está lista en
  16,7 ms (un campo), sale en el siguiente.
- **El dibujo de cada imagen tarda unos 20 ms** (DIB de 51 a 65 % con 30 imágenes: de 17 a 22 ms cada una). No cabe
  en un campo. El renderizador va con el reloj del sistema, así que subir el de la CPU no lo acorta.
- **La CPU trabaja unos 26 ms por imagen.** Con el registro de cada instrucción de 12 campos de la pelea (`--trace-pc`,
  del estado del campo 2300) y el programa del disco desensamblado: el 22,3 % de los relojes la CPU está en el bucle
  que espera la imagen siguiente (de `0C0F5DD8` a `0C0F5DFE`, que llama a una función vacía en `0C0FB46C`), y el
  77,7 % trabaja: 25,9 ms de cada 33,3. Tampoco cabe en un campo.
- **De ese trabajo, casi la mitad son esperas** (el 46,5 % de los relojes; 0,53 instrucciones por reloj): de la
  memoria, unos 22 puntos (cargas, guardados y `pref` a la cola de guardado, que va al TA de 32 en 32 bytes y espera
  unos 4,5 relojes cada vez); de la FPU, unos 18 (`fdiv` 3,9 relojes de espera cada uno, `ftrv` 4,1, `fipr` 7,7, `fsca`
  21); el resto, de saltos y otras. MEM (7 a 8 %) cuenta solo los pedidos a la RAM principal, no las cargas que
  esperan a la caché ni la cola de guardado.
- **El bucle de los vértices** (de `0C0E7400` a `0C0E7840`: `ftrv`, `fdiv` para la perspectiva, `fipr` y `pref` a la
  cola de guardado) se lleva el 32 % de todos los relojes, y el 43,5 % de los suyos es espera. Es código pensado para
  un SH-4 que hace dos instrucciones por reloj y sigue con otras mientras corre una división; aquí cada espera detiene
  todo.
- **Qué lo frena**: las dos cosas a la vez. Para 60 imágenes por segundo la CPU tendría que hacer en 16,7 ms lo que hoy
  hace en 26 (un 55 % más rápida) y el renderizador lo que hace en unos 20 (un 20 % más rápido). Mejorar solo una no
  sube de 30, porque la otra sigue sin caber en un campo. TA en 0: la CPU nunca espera a que el TA tome un pedido.

**Crazy Taxi**: arranca, pasa el aviso sin VMU ("Start game without saving"), los logos, el título, "Mode selection"
y "Arcade" (IMG de 24 a 60 en los menús, DIB de 9 a 35, IPC de 58 a 75, MEM 0 a 1).

**La pantalla amarilla tras "Arcade"** (2026-12-31): dura del campo 2100 al 2455, unos 355 campos (unos 6 s de
juego), y sigue sola a la elección de conductor. No es del simulador ni de la falta del VMU: el juego suelta sus
recursos uno por uno (función `0C02EDFC`, desde el número 2000 hasta el final de su tabla) y por cada uno prueba hasta
100 veces a soltarlo (`0C07FE94`) y a contar la memoria libre (`0C15A020`, que recorre tres listas de bloques con
`0C1540E0`); en ese rato no lee el disco ni usa el VMU ni dibuja. Es trabajo de la CPU, que en la placa va al mismo
ritmo que en el simulador, así que ahí también dura unos 6 s (el dueño la ve pasar en la placa).

**La demostración** (2026-12-31, el pedido del dueño: desde el título sin tocar nada, el juego arranca solo su
demostración con el motor del juego, el taxi por la ciudad, en el campo 2070):

| Ventanas (campos 2100 a 2330) | IMG | DIB | MEM | TA | IPC |
|---|---|---|---|---|---|
| la demostración | 12 a 18 | 20 a 41 | 4 a 8 | 0 | 48 a 53 |

- **Salen de 12 a 18 imágenes por segundo**, una cada 3 a 5 campos.
- **El dibujo no es lo que frena**: cada imagen tarda unos 20 ms en dibujarse (DIB entre IMG), y el renderizador pasa
  del 60 al 80 % del tiempo sin nada que hacer.
- **Lo que frena es la CPU**: en el registro de 12 campos (`--trace-pc`, del estado del campo 2300) no hay bucle de
  espera, trabaja todo el tiempo: unos 70 ms por imagen. Hace 0,42 instrucciones por reloj; el 57,6 % de los relojes
  espera, y casi todo eso es la FPU (unos 45 puntos de los 57,6), la memoria apenas unos 6.
- **La mitad del tiempo es una sola cuenta**: la función de `0C077AF0` (la distancia entre dos puntos: tres `fsub`,
  `fipr` y `fsqrt`), llamada 115.830 veces en 12 campos desde el bucle de `0C049110`, que busca el punto más cercano.
  Se lleva el 53 % de los relojes. Solo la espera de su `fsqrt` es el 21 % de todo: la FPU del core hace la raíz un bit
  por reloj, 30 relojes (`rtl/sh4_fpu.sv`), y la instrucción que sigue espera el resultado. El `fipr` añade unos 5
  relojes de espera por llamada.
- **Comparado con Power Stone**: allá las dos cosas no caben en un campo (CPU 26 ms, dibujo 20 ms, 30 imágenes por
  segundo); aquí el dibujo cabe de sobra y la CPU tarda tres o cuatro veces más que el dibujo. Para Crazy Taxi lo que
  más daría es una FPU más rápida en la raíz y en `fipr`: con la raíz a dos bits por reloj (como ya va la división, 17
  relojes) se ahorraría cerca del 10 % de los relojes en la demostración. Como casi no espera a la memoria, subir el
  reloj de la CPU en el OSD debería notarse casi entero aquí (90 MHz, un 22 % más), a diferencia de lo que vio el dueño
  con Virtua Tennis. Son estimaciones, sin probar.
- **En la placa a 90 MHz** (2026-12-31, el dueño, con la semilla 5 de la v0.3, en la demostración): "Si, al poner el
  90 la fluidez se nota mejorada en algo". Es su impresión, no una medida, y va en la dirección de lo calculado.

## La primera medición en la placa: Crazy Taxi, la demostración (2026-12-31)

El dueño grabó con el teléfono la línea de números durante unos 3 minutos de la demostración de Crazy Taxi (desde el
título sin tocar nada: el taxi por la ciudad y después la tabla de puntajes). Versión: la de medir de `e8a1dbb`, sin la
raíz rápida; la única semilla que tenía instalada era la 5 (sis +0,049, CPU −0,054, no cumple del todo). La CPU a
73,6 MHz: "El video estaba a 73.6 con la versión llamada medir, que esa versión no tiene el arreglo de raices" (el
dueño). **Es la medida del "antes"**: la misma escena con la versión para medir con la raíz (`claude/medir-raiz`) es
el "después". El video y las lecturas están en la carpeta del proyecto,
`placa-2026-12-31/` (`medir_video.mp4`, `medir_lecturas.csv`), fuera de git; las lecturas se copiaron a ojo de los
fotogramas, una cada 4 s (44 lecturas), y el encuadre cortó la parte de arriba de la pantalla.

| Tramo | IMG | DIB | MEM | TA | IPC |
|---|---|---|---|---|---|
| el título | 60 | 28 a 29 | | 0 | 64 a 72 |
| la demostración (44 lecturas, promedio y extremos) | 22 (16 a 33) | 49 (18 a 78) | 8 (5 a 11) | 0 | 50 (48 a 52) |

- **Salen unas 22 imágenes por segundo**, de 16 a 33. En el simulador, en un tramo corto de la demostración (campos
  2100 a 2330), salían de 12 a 18: la placa recorre más escenas y algunas son más livianas.
- **El dibujo de cada imagen tarda unos 23 ms** (DIB entre IMG; de 11 a 46 ms según la lectura). En el simulador daba
  unos 20. Las seis lecturas en que pasa de 33 ms (DIB de 67 a 78, de los 120 s en adelante) caen en la tabla de
  puntajes, con sus recuadros encima de la ciudad.
- **IPC 50 y MEM 8, como en el simulador** (IPC 48 a 53, MEM 4 a 8): la CPU rinde lo mismo en la placa que en el modelo,
  y casi no espera a la RAM. TA en 0: nunca espera para enviar triángulos.
- **Qué frena**: en casi toda la demostración, la CPU (el renderizador pasa la mitad del tiempo sin nada que hacer). En
  la tabla de puntajes el dibujo pesa más y se acerca a la CPU. Como IMG y DIB cuentan en ventanas distintas (60 campos y
  0,65 s), cada lectura suelta es aproximada; los promedios son lo que vale.

## La versión para medir con la raíz (rama `claude/medir-raiz`, 2027-01-01): no se compila, la reemplaza la siguiente

**Reemplazada el 2027-01-02 por `claude/medir-fdiv`** (abajo) antes de terminar de compilarse: el dueño tuvo varios cortes de energía y la división nueva
ya cumplía los tiempos. Queda aquí por el registro.

El tercer paso del orden de compilaciones que aprobó el dueño el 2026-12-31 (medir como está, la jugable con la raíz,
medir con la raíz), ahora que la raíz sola cumplió los tiempos (la v0.4, `claude/fsqrt-raiz`). Es `claude/medir` con
el `rtl/sh4_fpu.sv` de 6cdde9a, la raíz de dos bits por reloj sin las sumas cortas, y nada más; trae también la prueba
de la raíz (`sim/sh4/run_fsqrt.sh` y `tb_fsqrt.cpp`).

Comprobado: `run_fsqrt.sh` da 18.874.385 `fsqrt` y 4.194.321 `fsrra` iguales a la unidad anterior y a `sqrtf`
(`fsqrt` 19 relojes desde el arranque, antes 32; `fsrra` 35, antes 48); `MEDIR=1 sim/dc/lint.sh` sin redes con dos
manejadores y "lint OK". En el simulador esta misma combinación (medir más la raíz) ya se midió el 2026-12-31
(`docs/ESTADO.md` de `claude/fsqrt`, "La raíz cuadrada de dos bits por reloj"): Crazy Taxi hace un 3,3 % más de trabajo
en cuatro ventanas de la demostración y un 14 % en la escena de las distancias; Power Stone casi igual.

Compilar, una semilla (la 5, la que cumplió en la v0.3 y en la v0.4; la medir de `e8a1dbb` quedó a −0,054 con ella),
en una carpeta nueva:

1. Bajar la rama:

   ```
   git clone -b claude/medir-raiz https://github.com/K470r/DreamCast-MiSTer C:\dc-mraiz
   ```

2. Entrar en ella:

   ```
   cd /d C:\dc-mraiz
   ```

3. Compilar la semilla 5:

   ```
   tools\timing\semillas.bat "C:\intelFPGA_lite\17.0\quartus\bin64" 5
   ```

4. Subir `output_files\semillas.txt` y `output_files\semilla_5\Dreamcast.fit.summary`.

5. Ponerla al lado de las otras (la SD en la unidad `F:`), con otro nombre para no pisar la de medir sin la raíz:

   ```
   copy /y C:\dc-mraiz\output_files\semilla_5\Dreamcast.rbf F:\_Console\Dreamcast_medirraiz_20270101.rbf
   ```

Para comparar: la misma demostración de Crazy Taxi a 73,6 MHz, grabando la línea, como en el video del "antes".

## La versión para medir con la división y la raíz nuevas: el "después" (rama `claude/medir-fdiv`, 2027-01-02)

Es `claude/fdiv-dsp` (4e76a01: la v0.4 con la división y la raíz de tabla y multiplicadores, y el fondo del PowerVR registrado un reloj
antes) unida a `claude/medir-raiz` (ca7a126). De la versión normal solo la separan lo de medir: los macros `DC_MEDIR` y `DC_NO_VMU`, los dos
módulos de la línea y sus conexiones. **Sigue sin VMU**, por elección del dueño: los juegos dicen que no hay dónde guardar, y
`boot2.vhd` no se toca.

Con `claude/fdiv-dsp` esa misma lógica cumplió todos los tiempos en la semilla 1 (sistema +0,333, CPU +0,222; `docs/ESTADO.md`). Con la línea
de números y sin el VMU la colocación es otra, así que no se sabe qué semilla cumplirá aquí.

**Comprobado en el simulador** (`MEDIR=1 sim/dc/build.sh`, la misma lógica que compila Quartus):

- **Arranque en frío con la BIOS**, 340 campos desde el encendido: llega al logo y la línea sale abajo de la imagen. 20 ventanas comparadas con
  la cuenta aparte, 0 distintas.
- **Crazy Taxi, demostración** (campos 2301 a 2520, desde un estado guardado): 10 ventanas, 0 distintas.
- **Crazy Taxi, carrera** (2901 a 3010): 4 ventanas, 0 distintas.
- **Power Stone, pelea** (2301 a 2400): 2 ventanas, 0 distintas.
- Las tres corridas de los juegos gastaron los mismos relojes y las mismas instrucciones que la división nueva sin el fondo registrado: el arreglo no
  cambia la velocidad.
- `sim/dc/lint.sh` con `MEDIR=1` y sin él: "lint OK" y 0 redes con más de un manejador.
- La unión no toca la lógica de ninguna de las dos ramas: frente a `claude/fdiv-dsp` solo se suma lo de medir.

Lo que dice la línea en el simulador, con la unidad anterior y con la nueva, en los mismos campos (última lectura de cada tramo; el SH-4 a 72 MHz):

| tramo | unidad | IMG | DIB | MEM | TA | IPC |
|---|---|---|---|---|---|---|
| Crazy Taxi, demostración (segundo que cierra en el campo 2400) | anterior | 19 | 35 | 7 | 0 | 57 |
| | nueva | 25 | 48 | 10 | 0 | 55 |
| Crazy Taxi, carrera (campo 3000) | anterior | 22 | 41 | 7 | 0 | 58 |
| | nueva | 30 | 59 | 11 | 0 | 56 |
| Power Stone, pelea (campo 2340) | anterior | 30 | 53 | 8 | 0 | 57 |
| | nueva | 30 | 54 | 8 | 0 | 58 |

La lectura de Power Stone cubre también un tramo de antes de cargar el estado guardado. Son lecturas de un segundo suelto; la ganancia promediada (Crazy Taxi de 19 a 23 y de 22 a 28) está en `docs/ESTADO.md`. IMG es lo que debe subir; DIB sube
con IMG porque hay más imágenes que dibujar, e IPC casi no se mueve.

**Compilar**, en una carpeta nueva y sin apuro. Tres semillas: la 1 (la que cumplió con esta división), la 5 (la mejor de `claude/medir`) y la
3. Son unas 3 horas, y cada una queda guardada al terminar:

1. Bajar la rama:

   ```
   git clone -b claude/medir-fdiv https://github.com/K470r/DreamCast-MiSTer C:\dc-mfdiv
   ```

2. Entrar en ella:

   ```
   cd /d C:\dc-mfdiv
   ```

3. Compilar:

   ```
   tools\timing\semillas.bat "C:\intelFPGA_lite\17.0\quartus\bin64" 1 5 3
   ```

4. Subir `output_files\semillas.txt` y el `Dreamcast.fit.summary` de la carpeta de la semilla que cumpla (`output_files\semilla_1\`, por ejemplo).

5. Después de revisar los tiempos, ponerla al lado de las otras (la SD en la unidad `F:`). El comando para la semilla 1:

   ```
   copy /y C:\dc-mfdiv\output_files\semilla_1\Dreamcast.rbf F:\_Console\Dreamcast_medirfdiv_20270102.rbf
   ```

**Si se va la luz:** las semillas que ya salen en `semillas.txt` están completas. Para seguir con las demás:

1. Borrar la primera carpeta temporal:

   ```
   rmdir /s /q C:\dc-mfdiv\db
   ```

2. Borrar la segunda (si dice que no existe, no pasa nada):

   ```
   rmdir /s /q C:\dc-mfdiv\incremental_db
   ```

3. Repetir los pasos 2 y 3 de arriba, con los números que falten.

Si el corte fue mientras bajaba la rama, se borra la carpeta y se empieza desde el paso 1:

   ```
   rmdir /s /q C:\dc-mfdiv
   ```

**Para comparar con el "antes":** la demostración de Crazy Taxi a 73,6 MHz, desde el título sin tocar nada, con "Medir velocidad" encendida en el OSD y
grabando la línea unos 3 minutos, como en el video del 2026-12-31 (IMG 22 de promedio, de 16 a 33; DIB 49; MEM 8; TA 0; IPC 50).

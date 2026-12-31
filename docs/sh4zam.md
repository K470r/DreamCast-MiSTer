# La CPU contra las pruebas de sh4zam y contra el chip (2026-12-31, rama `claude/sh4zam`)

El dueño preguntó si [sh4zam](https://github.com/gyrovorbis/sh4zam) (biblioteca de matemáticas para la Dreamcast, MIT,
versión `afbf4ef` del 2026-12-29) servía para optimizar cálculos, y pidió: "Corre las pruebas, las mantendremos siempre
y cuando nos convengan para probar el core y encontrar errores" "o puntos a mejorar". Se corrieron en el simulador
(`sim/dc`) con la CPU de `claude/fsqrt` (5660d07) y, las que se indican, con la de la v0.3 (`main`, 90e52a6). Nada de
la CPU se cambió: aquí van solo los hallazgos.

## Resumen

- **Errores de la CPU: ninguno** en las pruebas de sh4zam.
- **Diferencias con el chip:** FIPR y FTRV salen iguales bit a bit. FSCA (seno y coseno) y FSRRA (raíz inversa) no: dan
  un valor muy cercano, pero otro.
- **Puntos a mejorar:** FSCA y FSRRA son hoy las instrucciones más lentas de la FPU (40 y 36 relojes). El chip las hace
  con las mismas multiplicadoras de FIPR y FTRV; hacerlo así las dejaría iguales al chip y en cerca de la mitad de
  relojes (estimado). En Crazy
  Taxi y Power Stone pesan poco; lo que más pesa allí sigue siendo lo de `ESTADO.md`.
- **Falta en el core:** los contadores de rendimiento (PMCR y PMCTR) leen siempre 0.

## 1. Las pruebas de sh4zam

Se compilan sin sistema operativo (`sim/dc/tests/sh4zam/`), con un reemplazo propio y corto de libgimbal, KallistiOS y
`<print>` (`shim/`). sh4zam no se copia al repo: `run.sh` lo baja en la versión probada. Sus comparaciones de velocidad
quedan apagadas (usan los contadores que el core no tiene). La FPU va al par y con subnormales a cero, como en
KallistiOS.

| Suite | Casos que pasan | Fallan | Tarda | También con |
|---|---|---|---|---|
| vectores | 116 | 0 | 1 min | v0.3; redondeo hacia cero |
| cuaterniones | 49 | 0 | 1 min | v0.3; redondeo hacia cero |
| trigonometría | 27 | 0 | 1,5 min | v0.3; redondeo hacia cero |
| matrices | 73 | 0 | 1,5 min | v0.3; redondeo hacia cero |
| XMTRX | 189 (y 1 que salta sh4zam) | 0 | 1,7 min | v0.3; redondeo hacia cero |
| complejos | 65 | 0 | 4,5 min | v0.3 |
| escalares | 74 | 1, del arnés | 7 min | v0.3, la misma |
| memoria | 12 de 14 | 0 | 1,5 min sin los largos | v0.3, los primeros 8 |

La única falla, `constants` de la suite escalar, es del arnés: esta cadena compila con `double` de 32 bits, así que
`ln2 / ln10` se redondea dos veces (`0x1.344134p-2`) y no coincide con la constante exacta de sh4zam (`0x1.344136p-2`).
En el PC da lo mismo con las dos cuentas. `perspective` la salta la propia sh4zam. `memmove` y `memset` no se terminaron:
son miles de copias comprobadas byte a byte (se cortaron tras más de 20 minutos cada uno) y no usan la FPU. `memcpy`, también
largo, pasó; `run.sh` deja fuera los tres.

**Qué tan finas son.** Comparan contra cglm o newlib con tolerancias de 10^-3 a 10^-6, y esa referencia corre en la
misma CPU. Para saber qué detectan se pusieron tres errores a propósito, cada uno en una copia del core:

| Error puesto a propósito | sh4zam | `fpu_chip` (abajo) |
|---|---|---|
| guardar un registro sin esperar a que termine la división | lo ve: 13 fallas en vectores, cuaterniones y trigonometría | no lo ve |
| FSCA sin interpolar (error de hasta 1,5·10^-3) | lo ve: 115 fallas en las cinco cortas | lo ve |
| FIPR y FTRV sin redondear (1 unidad del último bit) | no lo ve | lo ve |

Se complementan: sh4zam encuentra fallas de la tubería y errores grandes; las diferencias finas necesitan el modelo del
chip.

## 2. Contra el modelo del chip

skmp (Stefanos Kornilios Mitsis Poiitidis) midió FIPR, FTRV, FSCA y FSRRA en una Dreamcast y publicó un modelo en C
que las repite bit a bit (`sim/sh4/ref/skmp_fpu/sh4_fpu_approx.h`, MIT, con su aviso; tomado de su gist
`4bd7b38149fc455978b5104201573236`; el repo lo citaba en `../ref`, pero no estaba). Dos pruebas nuevas:

- `sim/dc/tests/bare/fpu_chip.c`: las cuatro en la CPU completa, con números al azar, ceros, infinitos y NaN, en los dos
  redondeos. Falla si FIPR o FTRV cambian un bit, o si FSRRA o FSCA se salen de lo de hoy.
- `sim/sh4/run_aprox_chip.sh`: en el PC, en 2 s, todas las mantisas de FSRRA y todos los ángulos de FSCA con la cuenta
  que hace el core.

| Instrucción | Igual al chip | La mayor diferencia | Error contra el valor exacto: chip / core |
|---|---|---|---|
| FIPR, FTRV | todas (100 y 160 por redondeo aquí; 200.000 de cada una en `run_fpu.sh`) | 0 | |
| FSRRA | 59,6 % de 16.777.216 | 3 unidades del último bit | 1,85·10^-7 / 0,89·10^-7 (relativo) |
| FSCA (seno) | 5,5 % de 65.536 | 2^-21,2 (4·10^-7) | 2^-23,1 / 2^-21,6 (absoluto) |

- El core calcula FSRRA como Flycast (raíz y luego división): es más exacta que la del chip, pero no igual.
- FSCA sale de una tabla de 1.024 entradas con interpolación lineal (`rtl/fsca_unit.sv`), unas tres veces menos precisa
  que la del chip. Además, para el ángulo 0x8000 el core da -0 y el modelo del chip +0 (el comentario de `fsca_unit.sv`
  dice que la tabla del chip tiene -0).
- **Lo que significa:** diferencias así no se ven en pantalla. Podrían importar en un juego que compare exactamente o
  que repita una partida grabada sumando errores; no se ha visto ningún caso.

QEMU 8.2 no sirvió de segunda referencia: toma FIPR como instrucción ilegal con FPSCR.PR = 0.

## 3. Cuántos relojes cuesta cada instrucción

`sim/dc/tests/bare/fpu_clk.c` lo mide desde el propio programa con el TMU, así que también se puede correr en la placa.
"Seguidas": cada una con registros que las otras no usan. "En cadena": cada una usa el resultado de la anterior.
La columna del SH-4 da cada cuántos relojes puede empezar otra y en cuántos está el resultado.

| Instrucción | v0.3 | `claude/fsqrt` | `claude/fdiv-dsp` | SH-4 de la consola |
|---|---|---|---|---|
| FSCA | 40 | 40 | 40 | sin dato confirmado; 4 pasos por las multiplicadoras |
| FSRRA | 49 | 36 | 13 | sin dato confirmado; 3 pasos por las multiplicadoras |
| FSQRT | 33 | 20 | 7 | resultado en 11 |
| FDIV | 19 | 19 | 8 | resultado en 12 |
| FTRV | 15 | 15 | 15 | resultados en 4 a 7 |
| FIPR | 11 | 11 | 11 | 1 / 4 |
| FMAC | 5 | 5 | 5 | 1 / 3 |
| FADD, FSUB | 5 | 4 | 5 | 1 / 3 |
| FMUL, FLOAT | 3 | 3 | 3 | 1 / 3 |
| FCMP, FTRC | 3 | 3 | 3 | 1 / 3 |
| FMOV entre registros, cargas y guardados de 32 bits en caché, FSCHG, FRCHG, PREF | 1 | 1 | 1 | 1 |
| FMOV.D (64 bits) en caché | 2,4 | 2,4 | 2,4 | 1 |
| Un vértice: cargar, FTRV, dividir por w, guardar | 51 | 51 | 40 | |

`claude/fdiv-dsp` (2027-01-01) es la v0.4 con la división y la raíz de tabla y multiplicadores; no lleva las sumas cortas de
`claude/fsqrt`, por eso FADD sigue en 5. Con ella pasan también las cinco suites cortas (454 casos, al par y hacia cero) y
`fpu_chip` (`docs/ESTADO.md`).

- Seguidas o en cadena, en el core cuestan lo mismo: la FPU no empieza una suma o un producto hasta acabar el anterior.
  El chip empieza una por reloj. Es la "FPU encadenada" de `ESTADO.md`.
- Detrás de una división sí caben otras: FDIV con tres FMUL detrás cuesta los mismos 19 (con `claude/fdiv-dsp`, 13).
- Fuentes de la columna del SH-4: la descripción de la tubería en GCC (`gcc/config/sh/sh4.md`), la documentación de
  sh4zam (FTRV) y dreamcast.wiki (FIPR). Los de FSCA y FSRRA no se encontraron en una fuente legible; los pasos son los
  del modelo de skmp.
- La consola va además a 200 MHz y emite hasta dos instrucciones por reloj; el core, a 73,6 MHz y una.

## 4. Puntos a mejorar, por lo que pesan en los juegos medidos

Los pesos son los de `ESTADO.md` ("La próxima mejora de la CPU"), medidos en Crazy Taxi y Power Stone.

| Punto | Crazy Taxi | Power Stone | Comentario |
|---|---|---|---|
| FPU encadenada (suma, resta y producto, una por reloj) | ~6 % | ~2 % | lo que estas medidas señalan más claro; no cabe sin quitar algo |
| FIPR y FTRV más cortos | ~3 % | ~2 % | riesgo alto para los tiempos |
| FSCA y FSRRA con las multiplicadoras de `sh4_fvec` | sin medir | sin medir | deja las dos iguales al chip; estimado, sin construir: unos 20 y 17 relojes (4 y 3 pasos que se esperan entre sí) en vez de 40 y 36. Necesita la tabla de coeficientes (51 palabras) y el control de los pasos. Libera la tabla y la unidad de `fsca_unit.sv` (162 ALM) |
| Contadores PMCR | 0 | 0 | solo para programas caseros: KallistiOS los usa para su reloj de nanosegundos (lo dicen las pruebas de sh4zam) y sh4zam para medir |

FSCA y FSRRA aparecen en muy pocos sitios del programa de los dos juegos (10 y 6 en Crazy Taxi, 7 y 6 en Power Stone,
contando el código sin correrlo, frente a unos 500 y 1.200 FDIV). FSCA suele estar en una función que se llama muchas
veces, así que cuánto pesa en cada imagen queda por medir con el registro de instrucciones de una partida.

## 5. Qué se conserva

| Prueba | Se conserva | Por qué |
|---|---|---|
| sh4zam: vectores, cuaterniones, trigonometría, matrices y XMTRX | sí, son las que `run.sh` corre por defecto (unos 4 minutos) | código real de juegos caseros; vieron dos de los tres errores puestos a propósito |
| `fpu_chip` y `run_aprox_chip.sh` | sí | las únicas que comparan con el chip; 40 s y 2 s |
| `fpu_clk` | sí | mide cada mejora de la FPU, en el simulador o en la placa; 45 s |
| sh4zam: escalares, complejos y memoria | solo a pedido (`run.sh todas`) | largas, y repiten instrucciones que ya cubren las cortas |
| comparaciones de velocidad de sh4zam | no | necesitan los contadores PMCR, que el core no tiene |

Conviene correr las cortas y `fpu_chip` antes de compilar en Quartus cualquier cambio de la CPU. En el repo queda solo
el arnés (unos 20 KB); si un día no convienen, basta con borrar `sim/dc/tests/sh4zam/`.

## Cómo correrlas

```
PREFIX=/opt/shz sim/toolchain/build_sh_elf_min.sh        # una vez: la cadena sh-elf (o la de KallistiOS)
sim/dc/build.sh                                          # el simulador
CROSS=/opt/shz/bin/sh-elf- sim/dc/tests/sh4zam/run.sh    # las cinco cortas; "todas" para las ocho
make -C sim/dc/tests/bare CC=/opt/shz/bin/sh-elf-gcc && sim/dc/run_tests.sh fpu_chip fpu_clk
sim/sh4/run_aprox_chip.sh                                # FSRRA y FSCA contra el chip, en el PC
REF=$PWD/sim/sh4/ref R=$PWD sim/sh4/run_fpu.sh           # la FPU sola, con FIPR y FTRV contra el chip
```

El simulador compila también con el Verilator 5.020 de Ubuntu 24.04.

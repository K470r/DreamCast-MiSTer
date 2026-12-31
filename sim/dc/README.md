# Simulador del core de Dreamcast (sim/dc)

Corre el core completo (todo `rtl/` sin el framework `sys/` de MiSTer) como un programa de C++ con Verilator, y modela
lo que en la placa está fuera de la FPGA: la DDR3 que se comparte con el ARM, la SDRAM, el lado HPS (Main_MiSTer
cargando la BIOS, la flash y los programas) y un monitor que mira la salida de video del conector. Así se prueba el
core sin el MiSTer, se ve cada señal por dentro y se compara contra Flycast.

Lo que solo se ve en la placa: el comportamiento real de la DDR3 del HPS (aquí es un modelo con latencia y
ocupación), los tiempos de la FPGA (para eso está Quartus, abajo) y la velocidad con juegos de verdad.

## Qué hay

| Parte | Archivo | Qué hace |
|---|---|---|
| Máquina completa | `tb_dc_top.sv`, `dcsim.cpp` | el core con puertos planos y sondas (instrucción retirada, excepciones, SCIF, registros, IRL) |
| DDR3 del HPS | `../common/ddr3port.h` | latencia de lectura, ocupación aleatoria y ráfagas del ARM (`--hps-traffic`) |
| SDRAM | `../common/sdram_model.h` | el chip con sus tiempos verificados; la RAM de sonido va allí como en la placa |
| Lado HPS | `dcsim.cpp` | BIOS, flash, imagen o programa; directo o por el puerto del cargador (`--load hps`) |
| Monitor | `inc/video_capture.h` | arma campos y cuadros entrelazados desde `rgb`, `ce_pix`, blanking y campo |
| Arranque mínimo | `stub/stub_bios.S` | propio, para correr programas sin la BIOS de Sega (cachés encendidas, salta al programa) |
| Pruebas por bloque | `tests/bare/` | SH-4 (ALU, FPU), store queues, video por frame buffer, AICA; cada una se verifica sola |
| Flycast | `../flycast/` | frontend sin pantalla para correr lo mismo en Flycast y comparar |
| Herramientas | `tools/` | comparación de imágenes, informe contra Flycast |
| Quartus | `../quartus/`, `.github/workflows/quartus.yml` | compilar en GitHub Actions y medir recursos y tiempos |

Mapa de memoria: por defecto el del Dreamcast (fase 1: `DREAMCAST` y los demás macros de `Dreamcast.qsf`, con el
GD-ROM sin disco y el mando estándar), con la BIOS y la flash donde las deja el HPS (`inc/dcmap.h`, copiado de
`rtl/aw_pkg.sv`). `MAP=compat ./build.sh` compila en cambio la rama Atomiswave de `aw_sys.sv` con
`compat/aw_cart.sv` y `compat/aw_io.sv`, que fue lo que se usó antes de la fase 1.

## Requisitos

Ubuntu 24.04 o parecido: `g++`, `make`, `zlib1g-dev`, `python3`, Verilator 5.0x (probado con 5.054, compilado desde
github.com/verilator/verilator), `ffmpeg` para `--video` y GTKWave para las ondas. Para las pruebas:
`gcc-sh4-linux-gnu` de Ubuntu sirve, y la cadena sh-elf de KallistiOS es mejor (`../toolchain/build_sh_elf.sh`).

## Uso

```
cd sim/dc
./build.sh                    # obj/dcsim (TRACE=1 para la versión con ondas FST, THREADS=n, MEM=snd|main|ddr)
./run_tests.sh                # todas las pruebas por bloque
./obj/dcsim --stub stub/stub_bios.bin --exe tests/bare/video_fb.elf --fields 20 --every 2 --video --wav --out salida
```

`FDIV_AB=1 ./build.sh` pone las dos divisiones de la CPU (la nueva, `sh4_fdiv.sv`, y la anterior) y `dcsim --fdiv
antes|nueva` dice de cuál toma la CPU los resultados y los relojes: sirve para medir el antes y el después desde un
mismo estado guardado. Con `antes` compara además cada resultado de las dos y se detiene si uno difiere.

`tools/estado_viejo.py vieja nueva [nombre=nombre]`: deja que un simulador recién compilado lea los estados
(`--save-at`) de uno anterior cuando el RTL cambió poco; parcha la carpeta de compilación nueva (explicación en el
archivo). Después, `make -C nueva -f Vtb_dc_top.mk`.

Con la BIOS propia (volcado de tu consola; nunca va al repo, el `.gitignore` lo impide):

```
./obj/dcsim --bios /mnt/project-files/dreamcast-fpga/dc_boot.bin --flash .../dc_flash.bin --fields 600 --every 30 \
    --save-at 300 estados/bios300 --out bios
./obj/dcsim --restore estados/bios300 --fields 60 --every 1 --trace-regs 0 60 --out bios_desde_300
```

Opciones principales (`./obj/dcsim --help` da todas):

| Opción | Qué hace |
|---|---|
| `--bios`, `--flash`, `--image`, `--exe`, `--stub` | lo que el HPS carga |
| `--load hps` | carga por el puerto del cargador, una palabra por reloj, como Main_MiSTer |
| `--fields n`, `--clocks n` | cuánto simular |
| `--cpu-mhz`, `--sys-mhz` | relojes (72 y 81 MHz por defecto, como el core) |
| `--ddr-lat`, `--ddr-busy`, `--hps-traffic pct largo` | la DDR3 compartida con el ARM |
| `--maple guion` | mandos por campo (`inc/maple_script.h`): `300+30 0 RIGHT A` |
| `--cable vga\|rgb\|compuesto` | lo que el puerto A le dice a la BIOS (por defecto compuesto) |
| `--max-exc n` | corta si el SH-4 toma n excepciones (las pruebas usan 2000) |
| `--every n`, `--fb`, `--video`, `--wav` | cuadros PNG del conector (y del frame buffer), MP4, audio WAV |
| `--trace-pc a b`, `--trace-regs a b` | cada PC retirado y cada acceso a registro (con su zona: SB, PVR, TA, AICA, GDROM, MAPLE...) |
| `--fst a b` | ondas FST para GTKWave en esos campos (binario `obj_trace/dcsim_trace`) |
| `--dump n main\|vram\|snd\|flash\|all` | volcados de memoria |
| `--save-at n pref`, `--restore pref` | estados completos: reanudar da exactamente lo mismo que la corrida de corrido |
| `--until texto`, `--after n` | parar cuando el programa imprime algo por el SCIF |

Salidas en `--out`: `frames/`, `video.mp4`, `audio.wav`, `scif.log`, `pc.trace`, `regs.trace`, `exc.log`,
`mem_*.bin`, `wave.fst` y `stats.json` (relojes, instrucciones, segundos por campo, tráfico de DDR3).

## Pruebas por bloque

Programas sin sistema operativo en `tests/bare/` que corren con el arranque mínimo, imprimen por el SCIF y terminan con
`DCTEST PASS` o `DCTEST FAIL`. Una prueba puede traer `<nombre>.args` (opciones de dcsim) y `<nombre>.check.py` (revisa
la imagen o el sonido que quedó). Hoy:

- `cpu_alu`, `cpu_fpu`: aritmética entera y de punto flotante (con FPSCR.RM = hacia cero, como la deja la BIOS).
- `video_fb`: la CPU llena un frame buffer RGB565 por store queues y programa el modo 640x480 NTSC entrelazado como
  KallistiOS; el cuadro capturado del conector se compara pixel a pixel con el esperado.
- `aica_tone`: la CPU programa el canal 0 del AICA con un seno en bucle; `audio.wav` debe tener 689 Hz en los dos lados.
- `cpu_fpu_double`: FPU en doble precisión. Falla conocida (`.xfail`): el SH-4 del core aún no la tiene.

- `fpu_chip`: FIPR, FTRV, FSRRA y FSCA en la CPU completa contra el modelo del chip de skmp (`../sh4/ref/skmp_fpu/`).
  FIPR y FTRV deben salir iguales bit a bit; FSRRA y FSCA, dentro de lo que dan hoy (`docs/sh4zam.md`).
- `fpu_clk`: escribe cuántos relojes cuesta cada instrucción de la FPU, medidos con el TMU. No comprueba valores.
  Estas dos solo se compilan con sh-elf (`../toolchain/build_sh_elf_min.sh` arma una cadena sin KallistiOS).

Las pruebas de la biblioteca sh4zam (`tests/sh4zam/run.sh`, que la baja; no va en el repo) corren también sin sistema
operativo: rutinas reales de vectores, matrices, cuaterniones y trigonometría. Resultados en `docs/sh4zam.md`.

Con KallistiOS (`tests/kos/`, necesita `source environ.sh` de KOS; el arranque mínimo responde lo justo a sus
llamadas a la BIOS):

- `kos_init`: KallistiOS completo hasta `main()` (temporizadores, interrupciones, hilos, Maple, modo de video).
- `ta_scene`: triángulo Gouraud, cuadrado plano y triángulo translúcido por el TA, comparado con `ta_scene.ref.png`
  (el mismo programa en Flycast). Falla conocida por la doble precisión: KallistiOS la usa al armar el fondo.

`run_tests.sh` marca `CONOCIDA` lo que falla con un `.xfail` al lado, y avisa si una falla conocida empieza a pasar.

## Lo que el simulador ya encontró en el core

- **Doble precisión:** el SH-4 no ejecuta instrucciones con FPSCR.PR = 1 (da instrucción ilegal). KallistiOS la usa
  en `pvr_begin_queued_render`, así que ningún programa de KOS con el PVR pasa de su primer cuadro.
- **FSCA y FSRRA:** muy cercanas a las del chip, pero no iguales (5,5 % y 59,6 % de los casos); FIPR y FTRV, iguales.
- **Contadores de rendimiento (PMCR y PMCTR):** no están; leen 0. KallistiOS los usa para su reloj de nanosegundos.
- **RGB565 a 24 bits:** el core repite los bits altos en los bajos; el chip pone ahí FB_R_CTRL.fb_concat (Flycast
  igual). Diferencia de hasta 7 por canal.
- **Cable y mando (resuelto en la fase 1):** con el mapa de compatibilidad KallistiOS veía un cable VGA y ningún mando;
  con el de la fase 1 ve el cable que se elija (`--cable`) y un "Dreamcast Controller" en A0.
- **Región:** sin flash cargada, KallistiOS no encuentra la partición 0 y da región -2 (esperado con el arranque mínimo).

## Comparación con Flycast

```
../flycast/build_flycast.sh                       # una vez: baja y compila Flycast como núcleo libretro, y fcref
python3 tools/compare_flycast.py tests/bare/video_fb.elf --fields 30 --every 5 --out cmp
```

Corre el mismo programa en los dos (Flycast con su BIOS HLE), empareja los cuadros por número y escribe `informe.md`
con PSNR, pixeles distintos y una imagen de diferencias. Flycast no es el chip: lo distinto se revisa caso por caso.
Primera diferencia encontrada: al expandir RGB565 a 24 bits, Flycast rellena los bits bajos con ceros (como manda
FB_R_CTRL.fb_concat = 0 en el chip) y el core repite los bits altos; por eso la tolerancia por defecto es 8.

## Velocidad medida (contenedor de 4 núcleos)

- Un hilo: ~200.000 relojes del sistema por segundo, unos 6,5 a 7 s por campo de video (0,25 % del tiempo real).
  Un segundo de Dreamcast son unos 7 minutos de simulación; por eso existen los estados guardables.
- Con más hilos de Verilator va más lento (2 hilos: 14,9 s por campo; 3 hilos: 20,1 s): el core tiene dos relojes y
  se evalúa en cada flanco, y la sincronización entre hilos cuesta más de lo que reparte. Lo mejor es un hilo por
  corrida y varias corridas a la vez (las pruebas, por ejemplo).
- `--savable` (estados) no cuesta velocidad; las ondas FST sí (unas 3 veces más lento mientras graban).

## Quartus

`sim/quartus/compile.sh [semilla]` compila con Quartus 17.0.2 Lite y deja `output_files/resumen.md` con ALM, bloques
de RAM, DSP y la holgura peor de cada reloj. En GitHub: Actions > Quartus > Run workflow (solo a mano, porque gasta
minutos de Actions de la cuenta). El instalador de Intel no se alcanza desde el entorno donde se armó esto.

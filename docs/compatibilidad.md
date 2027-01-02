# Compatibilidad de juegos

Pruebas en la placa del dueño (MiSTer DE10-Nano, CRT por SCART RGB). Versión: la del release v0.1 (036fe39, semilla 3),
cargando con "Load disc" y luego "Reset". La velocidad es una percepción de memoria del dueño, no una medida
("la percepción de velocidad es de mis recuerdos, no se puede confiar en los valores"). Reloj de la CPU: 73,6 MHz,
sin overclock (confirmado por el dueño el 2026-12-29).

| Juego | Fecha | Arranca | Imagen | Velocidad percibida | Notas |
|---|---|---|---|---|---|
| Yukawa Treasure Hunt (GDI) | 2026-12-25 | sí | bien | | el primer juego en la placa |
| Power Stone | 2026-12-29 | sí | bien | cerca del 80 % | |
| Marvel vs. Capcom 2 | 2026-12-29 | sí | bien | demo cerca del 90 %; la esfera de selección de personajes muy lenta | difícil elegir personaje |
| Crazy Taxi | 2026-12-29 | sí | | juego cerca del 50 %; menú casi normal | |
| Virtua Tennis | 2026-12-29 | sí | | juego cerca del 60 %; menú casi normal | |

Con el reloj de la CPU subido en el OSD ("CPU clock"), 2026-12-29, Virtua Tennis jugando:

| Reloj | Lo que vio el dueño |
|---|---|
| 73,6 MHz | cerca del 60 % |
| 90 MHz | se nota algo más rápido, pero no mucho |
| 101 MHz | casi igual que a 90 |
| 115,7 MHz | el juego se rompe: los gráficos hacen cosas raras |

Lo que se sabe de por qué van lentos y cómo medirlo: `docs/ESTADO.md`, "Velocidad de los juegos".

## La v0.3, semilla 2, en la placa (2026-12-30)

Una compilación de prueba: `claude/v0.3` (1f2463c), semilla 2, que **no cumple los tiempos** (la CPU 0,067 ns por debajo
de lo exigido a 73,6 MHz; `docs/ESTADO.md`). Lo que vio el dueño: "La semilla dos funciona muy bien la VMU y el disc,
carga el juego desde el menú de la bios luego de haberlo seleccionado, funciona a 73.6 lento como a 90 un poco mas
rápido y algo mas fluido".

| Qué | Resultado |
|---|---|
| El VMU (boot2.vhd) | funciona |
| "Juego" desde el menú de la BIOS, sin Reset | entra al juego (el arreglo de la v0.2) |
| Velocidad a 73,6 MHz | lenta |
| Velocidad a 90 MHz | algo más rápida y algo más fluida |

**El guardado en el VMU, en la placa (2026-12-30):** Crazy Taxi guardó su partida (23 bloques; el VMU A-1 queda con 177
libres) y el archivo siguió ahí tras un Reset, salir al menú de MiSTer y volver a cargar el core: "Sí, sigió ahí luego
de hacer un reset del sistema (reset y salir al menú, luego volver a cargar el core)". Es decir, el VMU se guardó en
`boot2.vhd` de la SD y se volvió a leer de ella. Foto en `dreamcast-fpga/placa-2026-12-30/vmu_crazy_taxi_guardado.png`
(fuera de git). Falta un apagado completo de la placa.

La hora del archivo en la foto (19:34) iba 5 horas adelantada: en Bogotá eran las 14:34. El core toma la hora local que
le manda el programa MiSTer, así que el MiSTer del dueño parece estar en UTC; se arregla en el MiSTer, no en el core
(`docs/instalar.md`, "La hora").

## La v0.3 publicada: semilla 5 de `claude/v0.3-tiempos` (2026-12-31)

La que cumple todos los tiempos y va en el release v0.3 (`docs/release-v0.3.md`). Lo que dijo el dueño mientras la
probaba en la placa: "va funcionando muy bien". Es el mismo comportamiento que la semilla 2 de arriba (los arreglos de
la rama son lógica equivalente); falta anotar con qué juegos la probó.

## La raíz rápida en la placa: `Dreamcast_raiz_20261231.rbf` (2026-12-31)

La semilla 5 de `claude/fsqrt-raiz` (6cdde9a: la v0.3 con la raíz cuadrada a dos bits por reloj, que cumple todos los
tiempos; `docs/ESTADO.md`), instalada al lado de la v0.3 y probada con Crazy Taxi. Lo que dijo el dueño, punto por
punto:

| Qué | Lo que vio el dueño |
|---|---|
| Fluidez | "Se nota un poquitín mas de fluidez que en la 0.3" |
| Música | "la música de offspring de la intro va un poco mejor en nuestra nueva versión del core con las raices" |
| Imagen | "Los fallos gráficos son los mismos entre las dos (algunos coches se hacen como invisibles)" |
| Guardado en el VMU | "La partida sigue ahí luego de reiniciar" |

Es su impresión, no una medida. En el simulador la raíz daba un 3 % más de trabajo hecho en la demostración y hasta un
14 % en la escena de las distancias (`docs/ESTADO.md`, "La raíz cuadrada de dos bits por reloj"). Los coches que se
hacen invisibles pasan igual en la v0.3: no son de la raíz.

**Los coches "como invisibles": falta confirmar si es un efecto del juego (2027-01-01).** Lo que precisó el dueño: "En
la partida / Cuando me acerqué demasiado a otro taxi / Se vió como medio transparente, a lo mejor es un efecto del juego
para permitir ver lo que va por delante, por ello prefiero primero tener una buena foto o video del tema". Pidió no
seguir buscándolo hasta mandar esa foto o video ("no persigamos lo de coches invisibles hasta que logre enviarte una
evidencia"): grabar el CRT con su teléfono no da una imagen clara.

Lo que ya se descartó en el simulador antes de parar (2027-01-01, con su volcado, la demostración desde el campo 2300 y
la carrera desde el 2900, una sonda en el constructor de listas del simulador; sin tocar `rtl/`):

- **Listas llenas:** ninguna entrada perdida por baldosa llena (`dropped` en 0), y los registros de una imagen ocupan
  unas 39 mil palabras de las 587 mil que hay.
- **Polígonos de dos volúmenes** (el constructor los salta enteros, `unsup`): el juego no manda ninguno en las listas
  opaca y traslúcida. Sí manda volúmenes modificadores (lista 1, de 17 a 39 parámetros por imagen), que el core salta:
  eso quita sombras, no coches.
- **Campos con imágenes distintas:** campo a campo, las filas de cada paridad muestran la imagen que toca (`dpic` de
  `holly_pvr`), en la demostración y en la carrera.
- **Triángulos dejados fuera:** en 10 imágenes de la demostración, de 30.672 triángulos opacos, el 25 % no toca ningún
  píxel (fuera de pantalla o muy pequeños), el 32 % se descarta por estar de espaldas (normal en modelos cerrados) y menos
  de 12 por imagen salen como malos o lejanos.

En las capturas del simulador no se vio. Quedaban por mirar, si hiciera falta: la precisión de la profundidad en los
polígonos largos del suelo y el orden de los traslúcidos, que el core ordena por polígono y el chip por píxel. Si es un
efecto del juego (hacer traslúcido un coche que tapa la cámara), lo que se vería es ese orden.

## Crazy Taxi y Power Stone en el simulador (2026-12-31)

Con los volcados del dueño (fuera de git) y la versión para medir del simulador (`docs/medir.md`). Power Stone llega a
la primera pelea y la juega a 30 imágenes por segundo: la CPU y el renderizador tardan más de un campo cada uno por
imagen. Crazy Taxi: la pantalla amarilla tras "Arcade" dura unos 6 s y sigue sola (es trabajo de la CPU, no del
simulador ni del VMU), y en su demostración salen de 12 a 18 imágenes por segundo: el dibujo cabe de sobra y la CPU
tarda unos 70 ms por imagen, la mitad calculando distancias con raíces cuadradas que la FPU hace en 30 relojes. En la placa, con la CPU a 90 MHz
(semilla 5 de la v0.3), el dueño vio la demostración así: "Si, al poner el 90 la fluidez se nota mejorada en algo"
(su impresión, sin medir).

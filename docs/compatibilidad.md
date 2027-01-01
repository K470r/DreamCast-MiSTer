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


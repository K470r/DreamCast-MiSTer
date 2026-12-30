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

Sin anotar todavía: con qué juego, y si una partida guardada sigue en el VMU tras apagar.

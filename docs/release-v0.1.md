# Release v0.1 (versión de prueba, 2026-12-29)

Primer release del core: la versión con la que el primer juego arrancó en un MiSTer, el 2026-12-25. Es una versión de
prueba (prerelease).

Lo publica el dueño en GitHub (Releases), con la etiqueta `v0.1` sobre `main` y marcado como versión de prueba:
desde la sesión de Claude GitHub no deja crear releases.

## Archivos

| Archivo | SHA-256 | De dónde sale |
|---|---|---|
| `Dreamcast.rbf` | 8906a2d4ad83d222db4e8b2af5023f1a1f813f4fdbbef8babb356bc7affe0f85 | Commit 036fe39 (rama `claude/fase2-sin-videocalc`; `main` en 0878401 tiene el mismo código: solo cambian la documentación, el README y `.gitignore`), Quartus Prime Lite 17.0.2, semilla 3 del Fitter (`tools\timing\semillas.bat`): setup CPU +0,051 ns, sistema +0,159 ns, hold y recovery cumplen (`docs/ESTADO.md`, "La fase 2 cabe"). La suma es la del archivo `output_files\semilla_3\Dreamcast.rbf` de esa compilación. |
| `MiSTer` | d9c60e9161b9f43ab8c41a7f0b655ddf39b836e5f38bfa7fdae18f826d953417 | Main_MiSTer 8b6dfa4 (github.com/MiSTer-devel/Main_MiSTer) con el soporte de Dreamcast de `hps/main_mister/` (el parche y `support/dreamcast/`), compilado con el compilador oficial de ARM 10.2-2020.11 (`hps/main_mister/README.md`). Lee los discos GDI y CHD. |
| `SHA256SUMS.txt` | | las dos sumas de arriba |

No hay BIOS, flash ni juegos en el release: cada quien pone los suyos.

## Qué funciona (probado en la placa)

La animación de arranque de la BIOS con su música, la fecha y hora (guardada en `boot1.vhd`), el menú, el mando
estándar y los sonidos del menú. Un disco GDI (Yukawa Treasure Hunt) cargado con "Load disc" en el OSD y después
"Reset" entra directo al juego. Salida directa (DV1) o analógica a un CRT de 15 kHz; RGB por SCART probado.

## Fallos conocidos

- Con el disco metido con la BIOS ya en el menú, "Juego" (Play) vuelve al menú tras unos segundos en negro: hay que
  cargar con "Load disc" y luego "Reset".
- No guarda partidas: todavía no hay VMU (está en otra rama).
- La pantalla de licencia de SEGA sale gris (arreglado en otra rama).
- Sin discos CDI. Sin escalador HDMI ni 31 kHz. La información de video del menú de MiSTer sale vacía (se quitó para
  que el core quepa).
- El SH-4 no tiene FPU de doble precisión; juegos que necesiten video YUV, sombras o la MMU no van todavía.

## Instalar y volver atrás

Los pasos completos están en `docs/instalar.md`. En corto:

1. MiSTer (DE10-Nano) con módulo de SDRAM.
2. En `games/Dreamcast/` de la SD: `boot0.rom` (tu BIOS), `boot1.rom` (tu flash) y una copia de la flash como
   `boot1.vhd`.
3. Guardar el `MiSTer` de la raíz de la SD como `MiSTer.oficial`, poner el `MiSTer` del release en su lugar y
   comprobar su suma.
4. Poner `Dreamcast.rbf` en `_Console`.
5. Para volver: copiar `MiSTer.oficial` sobre `MiSTer`. El actualizador de MiSTer (update_all o downloader) también
   pone el programa oficial y quita el soporte de discos; tras actualizar hay que volver a poner el del release.

## Licencia

GPL-3.0 (el SH-4 derivado de HS3: BSD-2). Las fuentes de cada binario son las de arriba, en este repositorio y en
github.com/MiSTer-devel/Main_MiSTer (GPL-3).

# Perfil de la CPU con el simulador (2026-12-31)

Para ver en qué gasta sus relojes el SH-4 en un juego, con el registro de instrucciones del simulador
(`dcsim --trace-pc desde hasta`, que escribe `pc.trace`: campo, reloj de la CPU y PC de cada instrucción retirada).

- `gdiiso.py dir_de_pistas 1ST_READ.BIN salida`: saca un archivo del ISO9660 de un GDI (pistas 3 y 4). El comienzo de
  la pista 4 va en la variable `T4` (el número de la línea 4 del .gdi; por defecto 487451). Lo sacado es del disco del
  dueño: queda en `/tmp`, nunca en git.
- `perfil.py pc.trace`: reparte los relojes por PC y por bloques de 64 bytes (cada instrucción se lleva los relojes
  hasta la siguiente).
- `esperas.py pc.trace desensamblado [desde hasta]`: los relojes de espera (los que pasan de 1) cargados a la
  instrucción que esperó para retirarse, agrupados por su mnemónico; las cargas y guardados se separan. `EXCL=a-b,c-d`
  deja fuera tramos de PC (por ejemplo el bucle que espera la imagen siguiente).

El desensamblado sale de `sh4-linux-gnu-objdump -D -b binary -m sh4 -EL --adjust-vma=0x0c010000 1st_read.bin`
(el programa del disco se carga en 8C010000; la traza da las direcciones sin los bits altos).
Resultados con Power Stone y Crazy Taxi en `docs/medir.md`.

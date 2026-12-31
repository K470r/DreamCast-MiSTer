#!/usr/bin/env python3
"""vmu_blank.py SALIDA: crea un VMU vacío y formateado de 128 KB para el core (games/Dreamcast/boot2.vhd).

El formato es el que documentan las guías públicas del sistema de archivos del VMU (docs/fase3-vmu.md):
- bloque 255, el raíz: 16 bytes 0x55 (formateado), la fecha de formato en BCD en 0x30, y desde 0x40 los datos del
  medio: tamaño (0xFF), partición 0, bloque raíz 255, FAT en el 254 (1 bloque), directorio en el 253 (13 bloques),
  forma del icono 0, 200 bloques de usuario, 31 (los que siguen, sin usar);
- bloque 254, la FAT: una entrada de 16 bits por bloque, 0xFFFC libre, 0xFFFA fin de cadena; el directorio va del
  253 al 241 encadenado hacia abajo;
- bloques 253 a 241, el directorio: vacío.
"""
import struct, sys, datetime

def bcd(v):
    return ((v // 10) << 4) | (v % 10)

def blank(when=None):
    img = bytearray(128 * 1024)
    root = 255 * 512
    img[root:root + 16] = b'\x55' * 16
    t = when or datetime.datetime(1999, 1, 1)
    img[root + 0x30:root + 0x38] = bytes([bcd(t.year // 100), bcd(t.year % 100), bcd(t.month), bcd(t.day),
                                          bcd(t.hour), bcd(t.minute), bcd(t.second), t.weekday()])
    struct.pack_into('<HHHHHHHBBHHI', img, root + 0x40, 0xFF, 0, 0xFF, 0xFE, 1, 0xFD, 13, 0, 0, 200, 31, 0)
    fat = [0xFFFC] * 256
    fat[255] = fat[254] = 0xFFFA
    for b in range(253, 241, -1):
        fat[b] = b - 1
    fat[241] = 0xFFFA
    struct.pack_into('<256H', img, 254 * 512, *fat)
    return bytes(img)

if __name__ == '__main__':
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    with open(sys.argv[1], 'xb') as f:   # no pisa un VMU que ya existe
        f.write(blank())

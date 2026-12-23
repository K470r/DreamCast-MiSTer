#!/usr/bin/env python3
"""Pone una hora (segundos desde 1950) en el bloque de configuración del sistema (id 5) de una flash de Dreamcast,
como hace el core al cargarla (rtl/dc_flash_time.sv): el último bloque con id 5 y CRC bueno de la partición de
usuario (0x1C000-0x1FFFF), bytes 2-5 la hora y 62-63 el CRC-16 (0x1021, inicio 0xFFFF, invertido) de los bytes 0-61.
Uso: dc_flash_time.py entrada.bin salida.bin segundos   (segundos = -1: solo lista los bloques)"""
import struct, sys

def crc(b):
    n = 0xffff
    for x in b[:62]:
        n ^= x << 8
        for _ in range(8):
            n = (((n << 1) ^ 0x1021) if n & 0x8000 else (n << 1)) & 0xffff
    return (~n) & 0xffff

def main():
    src, dst, secs = sys.argv[1], sys.argv[2], int(sys.argv[3])
    d = bytearray(open(src, 'rb').read())
    last = None
    for i in range(256):
        p = 0x1C000 + i * 64
        b = d[p:p + 64]
        if struct.unpack_from('<H', b, 0)[0] == 5 and crc(b) == struct.unpack_from('<H', b, 62)[0]:
            last = i
            t = struct.unpack_from('<H', b, 2)[0] | struct.unpack_from('<H', b, 4)[0] << 16
            print('bloque %d: hora %d (0x%08x), idioma %d' % (i, t, t, b[7]))
    if last is None:
        sys.exit('no hay bloque de configuración del sistema')
    if secs >= 0:
        p = 0x1C000 + last * 64
        struct.pack_into('<HH', d, p + 2, secs & 0xffff, secs >> 16)
        struct.pack_into('<H', d, p + 62, crc(d[p:p + 64]))
        open(dst, 'wb').write(d)
        print('bloque %d con la hora %d: %s' % (last, secs, dst))

main()

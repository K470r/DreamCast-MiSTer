#!/usr/bin/env python3
"""vmu_prueba.py SALIDA.bin SALIDA.hex: un VMU formateado (vmu_blank.py) con un archivo de datos de 2 bloques
(DCSIM_PRUEBA, bloques 199-198), para probar en el simulador que la BIOS lo borra y que el core guarda el cambio en la
SD (dcsim +vmusd=SALIDA.hex). El .hex es la misma imagen, un byte por línea."""
import struct, sys
sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__)))
from vmu_blank import blank, bcd
img = bytearray(blank())
# one data file of 2 blocks at 199-198: a VMS header (no checks of its CRC by the file list, a plain icon)
hdr = bytearray(640)
hdr[0:16] = b'PRUEBA VMU      '
hdr[16:48] = b'ARCHIVO DE PRUEBA DEL SIMULADOR '
hdr[48:64] = b'DCSIM           '
struct.pack_into('<HHHHI', hdr, 64, 1, 0, 0, 0, 0)
for i in range(16): struct.pack_into('<H', hdr, 96 + 2*i, 0xF000 | (i * 0x111 & 0xFFF))
for i in range(512): hdr[128 + i] = ((i // 16) % 16) * 0x11
img[199*512:200*512] = hdr[0:512]; img[198*512:198*512+128] = hdr[512:640]
fat = list(struct.unpack_from('<256H', img, 254*512)); fat[199] = 198; fat[198] = 0xFFFA
struct.pack_into('<256H', img, 254*512, *fat)
d = 253*512
img[d] = 0x33; img[d+1] = 0x00; struct.pack_into('<H', img, d+2, 199)
img[d+4:d+16] = b'DCSIM_PRUEBA'
img[d+0x10:d+0x18] = bytes([bcd(19), bcd(99), 1, 1, 0, 0, 0, 4])
struct.pack_into('<HH', img, d+0x18, 2, 0)
open(sys.argv[1], 'wb').write(img)
open(sys.argv[2], 'w').write(''.join('%02x\n' % b for b in img))

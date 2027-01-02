# perfil.py traza: reparte los relojes de la CPU por PC (cada instrucción se lleva los relojes hasta la siguiente)
# y por bloques de 64 bytes; imprime los más pesados.
import sys, collections
pc_c = collections.Counter(); pc_n = collections.Counter(); blk = collections.Counter()
prev = None; tot = 0; n = 0; first = None
for ln in open(sys.argv[1]):
    f, c, p = ln.split(); c = int(c); p = int(p, 16)
    if prev is not None:
        d = c - prev[0]; pc_c[prev[1]] += d; pc_n[prev[1]] += 1; blk[prev[1] & ~63] += d; tot += d
    else: first = c
    prev = (c, p); n += 1
print("instrucciones %d, relojes %d, IPC %.3f" % (n, tot, n / tot))
print("bloques de 64 bytes con más relojes:")
for b, c in blk.most_common(25): print("  %08X  %5.1f %%" % (b, 100 * c / tot))
print("PC con más relojes:")
for p, c in pc_c.most_common(30): print("  %08X  %5.1f %%  %d veces  %.2f relojes c/u" % (p, 100 * c / tot, pc_n[p], c / pc_n[p]))

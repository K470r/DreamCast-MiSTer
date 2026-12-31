#!/usr/bin/env python3
# drivers.py emu.xml: busca redes con más de un manejador entero en cada módulo del árbol que Verilator elaboró
# (verilator --xml-only). Cuenta como manejador un assign continuo (los de una constante, Verilator los guarda como
# initial), la salida de una instancia y cada proceso always que escribe la variable entera; un valor inicial junto a
# un always no es un choque. Verilator acepta dos manejadores de un wire sin avisar; Quartus no (error 10028).
import sys, collections, xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
bad = 0
for mod in root.iter('module'):
    drv = collections.defaultdict(list)
    def lhs_name(node):
        kids = list(node)
        if not kids: return None
        l = kids[-1]
        return l.get('name') if l.tag == 'varref' else None
    for ca in mod.iter('contassign'):
        n = lhs_name(ca)
        if n: drv[n].append('assign ' + ca.get('loc', ''))
    for inst in mod.iter('instance'):
        for p in inst.findall('port'):
            if p.get('direction') == 'out':   # inout (gamma_bus de sys/) se maneja en tres estados
                v = p.find('varref')
                if v is not None and len(list(p)) == 1: drv[v.get('name')].append('salida de %s.%s %s' % (inst.get('name'), p.get('name'), p.get('loc', '')))
    for ini in mod.iter('initial'):
        for a in ini.findall('assign'):
            n = lhs_name(a)
            if n: drv[n].append('initial ' + a.get('loc', ''))
    for al in mod.iter('always'):
        seen = set()
        for a in al.iter():
            if a.tag in ('assign', 'assigndly'):
                n = lhs_name(a)
                if n and n not in seen: seen.add(n); drv[n].append('always ' + al.get('loc', ''))
    for n, d in drv.items():
        d = sorted(set(d))   # un mismo sitio repetido es una copia de un generate, no otro manejador
        if len(set(x.split(' ')[-1] for x in d)) < 2: continue   # todo del mismo sitio: copias de un generate
        net = [x for x in d if x.startswith(('assign', 'salida'))]
        ini = [x for x in d if x.startswith('initial')]
        alw = [x for x in d if x.startswith('always')]
        if len(net) + len(ini) > 1 or (net and alw) or (net and ini):
            bad += 1
            print('%s: %s tiene %d manejadores: %s' % (mod.get('name'), n, len(d), '; '.join(d)))
print('redes con más de un manejador: %d' % bad)
sys.exit(1 if bad else 0)

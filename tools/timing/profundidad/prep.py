# prep.py file.sv ...: rewrites copies of the core's SystemVerilog into what Yosys's own reader takes (in place: run it
# on copies only, as profundidad.sh does). For measuring logic depth, never for building.
#   - return x; in a function -> name = x; (Yosys 0.72 takes no return)
#   - "module m import pkg::*; #(" -> "import pkg::*; module m #(" (no import in the header)
#   - unpacked array ports, "input logic [15:0] pad [0:3]" -> packed "input logic [3:0][15:0] pad"
import re, sys
for p in sys.argv[1:]:
    s = open(p).read()
    s = re.sub(r'module (\w+)\s*\n\s*import (\w+)::\*;', r'import \2::*;\nmodule \1', s)
    s = re.sub(r'(input|output)(\s+logic\s*(?:signed\s*)?)\[(\d+):0\](\s+)(\w+)\s*\[0:(\d+)\]',
               lambda m: '%s%s[%s:0][%s:0]%s%s' % (m.group(1), m.group(2), m.group(6), m.group(3), m.group(4), m.group(5)), s)
    out = []; fn = None
    for l in s.split('\n'):
        m = re.search(r'function\s+automatic\s+logic\s*(?:signed\s*)?\[[^\]]*\]\s*(\w+)', l)
        if m: fn = m.group(1)
        if fn and re.search(r'\breturn\b', l): l = re.sub(r'\breturn\s+(.*?);', fn + r' = \1;', l)
        if 'endfunction' in l: fn = None
        out.append(l)
    open(p, 'w').write('\n'.join(out))

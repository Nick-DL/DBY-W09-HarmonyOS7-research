#!/bin/bash
# Does the H7 libbegetutil param workspace use plain files (tmpfs) or a kernel
# char device with ioctls? Answer from its symbol/string/import evidence.
set -u
LIB=/var/tmp/wki-probe/libbegetutil
echo "=== $LIB size=$(stat -c%s "$LIB") ==="
echo '--- strings: parameters/device/param files ---'
strings -a "$LIB" | grep -iE '__parameters__|/dev/|ioctl|param_service|persist_param' | head -30
echo
echo '--- imported symbols ---'
readelf --dyn-syms "$LIB" 2>/dev/null | grep -E ' UND ' | grep -iE 'ioctl|mmap|open|ftruncate|param|memfd|ashmem|shm' | head -30
echo
echo '--- exported param symbols ---'
readelf --dyn-syms "$LIB" 2>/dev/null | grep -iE ' (GLOBAL|WEAK) ' | grep -iE 'Param|Workspace' | head -30
echo
echo '--- ioctl call sites with recovered constants ---'
aarch64-linux-gnu-objdump -d --no-show-raw-insn "$LIB" > /tmp/libbegetutil.dis 2>/dev/null
python3 - /tmp/libbegetutil.dis <<'PYEOF'
import re, sys
lines = open(sys.argv[1], errors='replace').read().splitlines()
print('disasm lines:', len(lines))
for i, l in enumerate(lines):
    if not re.search(r'bl\s+[0-9a-f]+ <ioctl@plt>', l):
        continue
    vals = {}
    for j in range(max(0, i - 14), i):
        m = re.search(r'\b(mov|movz|movk)\s+(w\d+|x\d+), #(0x[0-9a-f]+)', lines[j])
        if not m:
            continue
        reg, val = m.group(2), int(m.group(3), 16)
        sh = re.search(r'lsl #(\d+)', lines[j])
        if m.group(1) == 'movk' and sh:
            vals[reg] = vals.get(reg, 0) | (val << int(sh.group(1)))
        else:
            vals[reg] = val
    print('ioctl@', l.strip().split(':')[0], {r: hex(v) for r, v in vals.items() if v})
PYEOF
echo
echo '--- near "/dev/__parameters__" xref (if string present) ---'
python3 - "$LIB" /tmp/libbegetutil.dis <<'PYEOF'
import sys
data = open(sys.argv[1], 'rb').read()
off = data.find(b'__parameters__')
print('file offset:', hex(off) if off >= 0 else 'absent')
if off < 0:
    raise SystemExit
lines = open(sys.argv[2], errors='replace').read().splitlines()
page, low = off & ~0xfff, off & 0xfff
for i, l in enumerate(lines):
    m = __import__('re').search(r'adrp\s+x(\d+), ([0-9a-f]+)', l)
    if not m or int(m.group(2), 16) != page:
        continue
    reg = 'x' + m.group(1)
    for j in range(i + 1, i + 3):
        if j < len(lines) and f'{reg}, {reg}, #{low:#x}' in lines[j]:
            for k in range(max(0, i - 6), min(len(lines), j + 18)):
                print(' ', lines[k])
            raise SystemExit
PYEOF

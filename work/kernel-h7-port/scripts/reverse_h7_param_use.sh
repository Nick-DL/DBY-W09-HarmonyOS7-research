#!/bin/bash
# Reverse the exact use of /dev/__parameters__ in H7 /system/bin/init.
set -u
INIT=/var/tmp/wki-probe/initbin
DIS=/tmp/init-h7.dis
if [ ! -s "$DIS" ]; then
  aarch64-linux-gnu-objdump -d --no-show-raw-insn "$INIT" > "$DIS"
fi
echo "=== exact strings/offsets ==="
strings -a -t x "$INIT" | grep -nE '__parameters__' | head
python3 - "$INIT" "$DIS" <<'PYEOF'
import re, sys
init, dis = sys.argv[1], sys.argv[2]
data = open(init, 'rb').read()
# ELF section info: .rodata vaddr == file offset in this image (checked earlier for init_early;
# verify with readelf output printed below if needed)
needles = [b'/dev/__parameters__/', b'/dev/__parameters__']
offs = {}
for n in needles:
    off = data.find(n)
    while off >= 0:
        offs.setdefault(n.decode(), []).append(off)
        off = data.find(n, off + 1)
print('file offsets:', offs)
lines = open(dis, errors='replace').read().splitlines()
# For each candidate VA assume file offset == vaddr first; check section mapping manually.
for name, offlist in offs.items():
    for off in offlist:
        # find adrp to page and add with matching low 12 bits, i.e. VA == off (rodata vaddr==offset here)
        page = off & ~0xfff
        low = off & 0xfff
        hits = []
        for i, ln in enumerate(lines):
            m = re.search(r'adrp\s+x(\d+), ([0-9a-f]+)', ln)
            if not m:
                continue
            if int(m.group(2), 16) != page:
                continue
            reg = 'x' + m.group(1)
            for j in range(i + 1, min(i + 3, len(lines))):
                m2 = re.search(r'add\s+' + reg + r', ' + reg + r', #(0x[0-9a-f]+)', lines[j])
                if m2 and int(m2.group(1), 16) == low:
                    va = int(lines[i].strip().split(':')[0], 16) if ':' in lines[i] else 0
                    hits.append((i, j))
                    break
        print(f'{name} @ file {off:#x} (page {page:#x}+{low:#x}) xrefs:', len(hits))
        for i, j in hits[:6]:
            print('  --- context ---')
            for k in range(max(0, i - 12), min(len(lines), j + 26)):
                print('   ', lines[k])
PYEOF
echo
echo '=== section header check for initbin ==='
readelf -S "$INIT" 2>/dev/null | grep -E '\.rodata|\.text|\.data\.rel\.ro'

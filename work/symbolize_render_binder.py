import pathlib
import re
import subprocess
import sys

root = pathlib.Path(__file__).resolve().parents[1]
log = root / 'outputs/reports' / (sys.argv[1] if len(sys.argv) > 1 else 'H7-RENDER-BINDER-CALLER.log')
stage = root / 'work/composer-probe-root'
lines = log.read_text(encoding='utf-8-sig', errors='replace').splitlines()
maps = []
for line in lines:
    entry = re.match(r'^([0-9a-f]+)-([0-9a-f]+)\s+r.x.\s+([0-9a-f]+)\s+\S+\s+\d+\s+(/\S+)', line)
    if entry:
        start, end, offset, path = entry.groups()
        maps.append((int(start, 16), int(end, 16), int(offset, 16), path))

for line in lines:
    entry = re.search(r'(BINDER|LATE|FAULT|EXIT)_FRAME depth=(\d+) lr=([0-9a-f]+)', line)
    if not entry:
        continue
    label, depth, address = entry.groups()
    pc = int(address, 16) - 4
    for start, end, offset, path in maps:
        if not start <= pc < end:
            continue
        guest_path = path.split('/h7-composer-wrapper-20261114/', 1)[-1].lstrip('/')
        elf = stage / guest_path
        if not elf.is_file():
            break
        headers = subprocess.check_output(['llvm-readelf', '-lW', elf], text=True)
        for header in headers.splitlines():
            fields = header.split()
            if not fields or fields[0] != 'LOAD' or 'E' not in fields:
                continue
            file_offset, virtual = (int(field, 16) for field in fields[1:3])
            if file_offset & ~4095 == offset:
                va = (virtual & ~4095) + pc - start
                symbol = subprocess.check_output(['llvm-symbolizer', '--obj=' + str(elf), hex(va)], text=True)
                print(label, depth, guest_path, hex(va), symbol.splitlines()[0])
                break
        break

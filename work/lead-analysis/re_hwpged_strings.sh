#!/bin/bash
# Resolve strings used by hwpged's power_watchdog write path.
set -u
BIN=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/hwpged.bin
python3 - "$BIN" <<'PY'
import sys, pathlib, struct
data = pathlib.Path(sys.argv[1]).read_bytes()
e_phoff = struct.unpack_from("<Q", data, 0x20)[0]
e_phentsize = struct.unpack_from("<H", data, 0x36)[0]
e_phnum = struct.unpack_from("<H", data, 0x38)[0]
segs = []
for i in range(e_phnum):
    off = e_phoff + i * e_phentsize
    p_type = struct.unpack_from("<I", data, off)[0]
    p_offset, p_vaddr, p_paddr, p_filesz, p_memsz = struct.unpack_from("<QQQQQ", data, off+8)
    if p_type == 1:
        segs.append((p_offset, p_vaddr, p_filesz))
def va2off(v):
    for off, va, sz in segs:
        if va <= v < va+sz:
            return off + (v-va)
    return None
def dump(va, n=120):
    o = va2off(va)
    if o is None: return f"{va:#x}: <unmapped>"
    s = data[o:o+n].split(b"\x00")[0]
    return f"{va:#x}: {s!r}"
for va in [0xb000+0xf4f, 0x9000+0x967, 0xc000+0x24f, 0x9000+0xc8e, 0xc000+0x215, 0xb000+0x92d, 0xa000+0xbc4]:
    print(dump(va))
# also dump all strings containing 'watchdog' or 'wdt'
import re
strs = [(m.start(), m.group().decode('latin1')) for m in re.finditer(rb'[ -~]{3,}', data)]
print("--- strings with watch/wdt/pet ---")
for off, s in strs:
    if re.search(r'watch|wdt|pet', s, re.I):
        print(f"{off:#x}: {s[:160]}")
PY

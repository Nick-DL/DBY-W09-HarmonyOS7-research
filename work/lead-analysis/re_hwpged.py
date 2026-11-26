#!/bin/bash
# Analyze hwpged: find /dev/power_watchdog usage and its write/ioctl constants.
set -u
BIN=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/hwpged.bin
ls -l "$BIN"
python3 - "$BIN" <<'PY'
import sys, pathlib, struct, subprocess
BIN = sys.argv[1]
data = pathlib.Path(BIN).read_bytes()
print("size", len(data), "magic", data[:4])
# ELF program headers
if data[:4] == b'\x7fELF':
    e_phoff = struct.unpack_from("<Q", data, 0x20)[0]
    e_phentsize = struct.unpack_from("<H", data, 0x36)[0]
    e_phnum = struct.unpack_from("<H", data, 0x38)[0]
    segs = []
    for i in range(e_phnum):
        off = e_phoff + i * e_phentsize
        p_type = struct.unpack_from("<I", data, off)[0]
        p_offset, p_vaddr, p_paddr, p_filesz, p_memsz = struct.unpack_from("<QQQQQ", data, off + 8)
        if p_type == 1:
            segs.append((p_offset, p_vaddr, p_filesz))
    def off2va(o):
        for off, va, sz in segs:
            if off <= o < off + sz:
                return va + (o - off)
    def sign_extend(x, bits):
        m = 1 << (bits-1)
        return (x ^ m) - m
    # list candidate strings
    import re
    for target in [b"/dev/power_watchdog", b"setPowerWatchdog"]:
        idx = data.find(target)
        if idx < 0:
            print("not found:", target); continue
        va = off2va(idx)
        print(f"string {target!r} file={idx:#x} va={va and hex(va)}")
        hits = []
        for seg_off, seg_va, seg_sz in segs:
            n = seg_sz // 4
            for k in range(n):
                oo = seg_off + k*4
                if oo+12 > len(data): break
                w = struct.unpack_from("<I", data, oo)[0]
                if (w & 0x9F000000) != 0x90000000: continue
                rd = w & 0x1F
                immlo = (w >> 29) & 3
                immhi = (w >> 5) & 0x7FFFF
                imm = sign_extend((immhi << 2) | immlo, 21) << 12
                pc = seg_va + k*4
                page = (pc & ~0xFFF) + imm
                for j in range(1, 4):
                    o2 = oo + j*4
                    w2 = struct.unpack_from("<I", data, o2)[0]
                    if (w2 & 0xFF800000) == 0x91000000:
                        rd2 = w2 & 0x1F; rn2 = (w2>>5) & 0x1F
                        imm12 = (w2>>10) & 0xFFF; sh = (w2>>22)&1
                        if rd2 == rd and rn2 == rd and page + (imm12<<12 if sh else imm12) == va:
                            hits.append(pc)
        print("xrefs:", [hex(h) for h in hits][:8])
        for pc in hits[:3]:
            r = subprocess.run(["llvm-objdump","-d","--no-show-raw-insn",
                                f"--start-address={pc-0x100:#x}", f"--stop-address={pc+0x140:#x}", BIN],
                               capture_output=True, text=True)
            print(r.stdout)
PY

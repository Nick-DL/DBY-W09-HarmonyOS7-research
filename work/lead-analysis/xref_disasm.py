#!/usr/bin/env python3
"""Generic aarch64 adrp/add xref + disassembly helper.

Usage: xref_disasm.py <elf> <string> [window_bytes]
"""
import struct, subprocess, sys

def load_elf(path):
    data = open(path, "rb").read()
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
    return data, segs

def off2va(segs, o):
    for off, va, sz in segs:
        if off <= o < off + sz:
            return va + (o - off)
    return None

def va2off(segs, v):
    for off, va, sz in segs:
        if va <= v < va + sz:
            return off + (v - va)
    return None

def sign_extend(x, bits):
    m = 1 << (bits - 1)
    return (x ^ m) - m

def xrefs(data, segs, target_va, maxhits=8):
    hits = []
    for seg_off, seg_va, seg_sz in segs:
        n = seg_sz // 4
        for k in range(n):
            oo = seg_off + k * 4
            if oo + 12 > len(data):
                break
            w = struct.unpack_from("<I", data, oo)[0]
            if (w & 0x9F000000) != 0x90000000:
                continue
            rd = w & 0x1F
            immlo = (w >> 29) & 3
            immhi = (w >> 5) & 0x7FFFF
            imm = sign_extend((immhi << 2) | immlo, 21) << 12
            pc = seg_va + k * 4
            page = (pc & ~0xFFF) + imm
            for j in range(1, 4):
                o2 = oo + j * 4
                w2 = struct.unpack_from("<I", data, o2)[0]
                if (w2 & 0xFF800000) == 0x91000000:
                    rd2 = w2 & 0x1F
                    rn2 = (w2 >> 5) & 0x1F
                    imm12 = (w2 >> 10) & 0xFFF
                    sh = (w2 >> 22) & 1
                    if rd2 == rd and rn2 == rd and page + (imm12 << 12 if sh else imm12) == target_va:
                        hits.append(pc)
                        if len(hits) >= maxhits:
                            return hits
    return hits

BIN = sys.argv[1]
target = sys.argv[2].encode()
window = int(sys.argv[3], 0) if len(sys.argv) > 3 else 0x100
data, segs = load_elf(BIN)
o = data.find(target)
if o < 0:
    print("string not found")
    sys.exit(1)
va = off2va(segs, o)
print(f"string at file {o:#x} va {va:#x}")
hits = xrefs(data, segs, va)
print("xrefs:", [hex(h) for h in hits])
for pc in hits:
    print(f"===== around {pc:#x} =====")
    r = subprocess.run(["llvm-objdump", "-d", "--no-show-raw-insn",
                        f"--start-address={pc - window:#x}",
                        f"--stop-address={pc + window:#x}", BIN],
                       capture_output=True, text=True)
    print(r.stdout)

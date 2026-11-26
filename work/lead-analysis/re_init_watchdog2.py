#!/usr/bin/env python3
"""Dump disassembly windows around xrefs to the InitWatchdog strings."""
import struct, subprocess

BIN = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/android-init.bin"
data = open(BIN, "rb").read()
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
    m = 1 << (bits - 1)
    return (x ^ m) - m

TARGETS = ["KickInitWatchdog", "init_watchdog socketpair success", "/sys/kernel/init_watchdog/init",
           "InitProcessWatchdog_UserStack", "hw_shutdown_wdt open failed"]

for s in TARGETS:
    o = data.find(s.encode())
    if o < 0:
        print(f"!! string {s!r} not found")
        continue
    target_va = off2va(o)
    print(f"\n########## {s!r} vaddr={target_va:#x}")
    hits = []
    for seg_off, seg_va, seg_sz in segs:
        n = seg_sz // 4
        for k in range(n):
            oo = seg_off + k * 4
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
                if o2 + 4 > len(data):
                    break
                w2 = struct.unpack_from("<I", data, o2)[0]
                if (w2 & 0xFF800000) == 0x91000000:
                    rd2 = w2 & 0x1F
                    rn2 = (w2 >> 5) & 0x1F
                    imm12 = (w2 >> 10) & 0xFFF
                    sh = (w2 >> 22) & 1
                    if rd2 == rd and rn2 == rd:
                        va2 = page + (imm12 << 12 if sh else imm12)
                        if va2 == target_va:
                            hits.append(pc)
    print(f"hits: {[hex(h) for h in hits]}")
    for pc in hits[:4]:
        print(f"--- disasm around {pc:#x}")
        r = subprocess.run(["llvm-objdump", "-d", "--no-show-raw-insn",
                            f"--start-address={pc - 0x140:#x}",
                            f"--stop-address={pc + 0x180:#x}", BIN],
                           capture_output=True, text=True)
        print(r.stdout)

#!/usr/bin/env python3
"""Find ARM64 adrp/add cross-references to given strings in android-init.bin,
then dump disassembly around each hit to recover the watchdog kick ioctl."""
import struct, subprocess, sys, re

BIN = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/android-init.bin"
TARGETS = {
    "/dev/hw_shutdown_watchdog": None,
    "/sys/kernel/init_watchdog/init": None,
    "hw_shutdown_wdt open failed": None,
    "KickInitWatchdog": None,
    "kick": None,
    "init_watchdog socketpair success": None,
}

data = open(BIN, "rb").read()
e_phoff = struct.unpack_from("<Q", data, 0x20)[0]
e_phentsize = struct.unpack_from("<H", data, 0x36)[0]
e_phnum = struct.unpack_from("<H", data, 0x38)[0]
segs = []
for i in range(e_phnum):
    off = e_phoff + i * e_phentsize
    p_type, p_flags = struct.unpack_from("<II", data, off)
    p_offset, p_vaddr, p_paddr, p_filesz, p_memsz = struct.unpack_from("<QQQQQ", data, off + 8)
    if p_type == 1:  # PT_LOAD
        segs.append((p_offset, p_vaddr, p_filesz))

def off2va(o):
    for off, va, sz in segs:
        if off <= o < off + sz:
            return va + (o - off)
    return None

def va2off(v):
    for off, va, sz in segs:
        if va <= v < va + sz:
            return off + (v - va)
    return None

def find_str(s):
    i = data.find(s.encode())
    return i

def sign_extend(x, bits):
    m = 1 << (bits - 1)
    return (x ^ m) - m

# locate target string offsets
tgt = {}
for s in TARGETS:
    o = find_str(s)
    if o >= 0:
        tgt[s] = off2va(o)
        print(f"string {s!r}: file_off={o} vaddr={tgt[s]:#x}")

# scan text for adrp/add pairs
text_entries = [(off, va, sz) for off, va, sz in segs if off2va(off) is not None]

def scan_for(target_va, window=0):
    hits = []
    for seg_off, seg_va, seg_sz in segs:
        n = seg_sz // 4
        for k in range(n):
            o = seg_off + k * 4
            w = struct.unpack_from("<I", data, o)[0]
            # adrp: 1|immlo(2)|10000|immhi(19)|Rd(5)
            if (w & 0x9F000000) != 0x90000000:
                continue
            rd = w & 0x1F
            immlo = (w >> 29) & 3
            immhi = (w >> 5) & 0x7FFFF
            imm = sign_extend((immhi << 2) | immlo, 21) << 12
            pc = seg_va + k * 4
            page = (pc & ~0xFFF) + imm
            # look ahead up to 3 instrs for matching add
            for j in range(1, 4):
                o2 = o + j * 4
                if o2 + 4 > len(data):
                    break
                w2 = struct.unpack_from("<I", data, o2)[0]
                # add xD, xN, #imm12 (64-bit, sf=1 op=0 S=0)
                if (w2 & 0xFF800000) == 0x91000000:
                    rd2 = w2 & 0x1F
                    rn2 = (w2 >> 5) & 0x1F
                    imm12 = (w2 >> 10) & 0xFFF
                    sh = (w2 >> 22) & 1
                    if rd2 == rd and rn2 == rd:
                        va2 = page + (imm12 << 12 if sh else imm12)
                        if va2 == target_va:
                            hits.append((pc, o + j * 4))
    return hits

for s, va in tgt.items():
    hits = scan_for(va)
    print(f"\n=== xrefs to {s!r} : {len(hits)} ===")
    for pc, o in hits[:6]:
        print(f"  adrp/add at {pc:#x} (file {o:#x})")
        start = va2off(pc) - 0x200
        start = max(0, start)
        stop = start + 0x500
        r = subprocess.run(["llvm-objdump", "-d", "--no-show-raw-insn",
                            f"--start-address={pc - 0x180:#x}",
                            f"--stop-address={pc + 0x2c0:#x}", BIN],
                           capture_output=True, text=True)
        print(r.stdout[:6000])
        break

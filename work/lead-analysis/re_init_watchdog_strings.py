#!/usr/bin/env python3
"""Resolve the string constants used by the init-watchdog kick functions."""
import struct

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

def va2off(v):
    for off, va, sz in segs:
        if va <= v < va + sz:
            return off + (v - va)
    return None

def dump(va, n=64):
    o = va2off(va)
    if o is None:
        return f"{va:#x}: <unmapped>"
    raw = data[o:o + n]
    s = raw.split(b"\x00")[0]
    return f"{va:#x}: {s!r} (raw={raw[:n].hex()})"

for va, label in [
    (0x36000 + 0x48a, "preferred kick path"),
    (0x38000 + 0x551, "write payload A (5 bytes)"),
    (0x1c000 + 0xb39, "write payload B (2 bytes)"),
    (0x23000 + 0x626, "write payload C (4 bytes)"),
    (0x24000 + 0x9cc, "klog str"),
    (0x23000 + 0x5f9, "klog str2"),
    (0x1d000 + 0xc5c, "klog str3"),
    (0x2d000 + 0x70a, "fallback path"),
]:
    print(f"{label:28s} {dump(va)}")

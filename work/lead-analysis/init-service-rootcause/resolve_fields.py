#!/usr/bin/env python3
"""Resolve key JSON field strings and inspect cfg-file parse order in H7 init."""
import re, subprocess
ROOT = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09"
ELF = ROOT + "/work/userspace-audit/elf/system/bin/init"
DIS = ROOT + "/work/userspace-audit/work-disasm/init.dis.txt"

def sections(elf):
    out = subprocess.run(["readelf", "-SW", elf], capture_output=True, text=True).stdout
    secs = []
    for line in out.splitlines():
        m = re.match(r"\s*\[\s*\d+\]\s+(\S+)\s+(\S+)\s+([0-9a-fA-F]+)\s+([0-9a-fA-F]+)\s+([0-9a-fA-F]+)", line)
        if m and m.group(2) != "NOBITS":
            secs.append((m.group(1), int(m.group(3), 16), int(m.group(4), 16), int(m.group(5), 16)))
    return secs

secs = sections(ELF)
data = open(ELF, "rb").read()
def read_cstr(va):
    for name, addr, off, size in secs:
        if addr <= va < addr + size:
            p = off + (va - addr); q = data.find(b"\x00", p); return data[p:q].decode("ascii", "replace")
    return "?"
for va in (0x10733, 0x13155, 0x13127, 0x12f2d, 0x13379, 0x133a1, 0x1336b, 0x11f0e, 0x1310f, 0x13179,
           0xc14d, 0x1b3dc, 0x1b3a0, 0x10726, 0x16d4, 0x156d4, 0x116d4):
    print(f"0x{va:x}: {read_cstr(va)!r}")

insns = []
for line in open(DIS, encoding="utf-8", errors="replace"):
    m = re.match(r"\s*([0-9a-fA-F]+):\s+(.*)$", line)
    if m: insns.append((int(m.group(1), 16), m.group(2).strip()))

# find refs to "services" and "jobs" strings
def find_va_bytes(s):
    for name, addr, off, size in secs:
        if name != ".rodata": continue
        p = data.find(s.encode() + b"\x00", off, off + size)
        if p >= 0: return addr + (p - off)
    return None
sv = find_va_bytes("services"); jv = find_va_bytes("jobs")
print("services str va", hex(sv) if sv else None, "jobs str va", hex(jv) if jv else None)
adrp = {}; refs = {sv: [], jv: []}
for i, (a, t) in enumerate(insns):
    m = re.match(r"adrp\s+x(\d+), 0x([0-9a-f]+)$", t)
    if m: adrp[m.group(1)] = int(m.group(2), 16); continue
    m = re.match(r"add\s+x(\d+), x(\d+), #0x([0-9a-f]+)$", t)
    if m and m.group(2) in adrp:
        va = adrp[m.group(2)] + int(m.group(3), 16)
        if va in refs: refs[va].append(a)
print("services refs:", [hex(x) for x in refs[sv][:10]] if sv else None)
print("jobs refs:", [hex(x) for x in refs[jv][:10]] if jv else None)

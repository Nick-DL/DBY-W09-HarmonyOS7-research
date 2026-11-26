#!/usr/bin/env python3
"""For every write to offset 0x1c (candidate Service.attribute), print nearby strings & calls to identify owner function."""
import re, subprocess
ROOT = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09"
ELF = ROOT + "/work/userspace-audit/elf/system/bin/init"
DIS = ROOT + "/work/userspace-audit/work-disasm/init.dis.txt"
OUT = ROOT + "/work/lead-analysis/init-service-rootcause"

def sections(elf):
    out = subprocess.run(["readelf", "-SW", elf], capture_output=True, text=True).stdout
    secs = []
    for line in out.splitlines():
        m = re.match(r"\s*\[\s*\d+\]\s+(\S+)\s+(\S+)\s+([0-9a-fA-F]+)\s+([0-9a-fA-F]+)\s+([0-9a-fA-F]+)", line)
        if m and m.group(2) != "NOBITS":
            secs.append((m.group(1), int(m.group(3), 16), int(m.group(4), 16), int(m.group(5), 16)))
    return secs

def strings(elf):
    secs = sections(elf); data = open(elf, "rb").read(); res = {}
    i, n = 0, len(data)
    while i < n:
        if 32 <= data[i] < 127:
            j = i
            while j < n and 32 <= data[j] < 127: j += 1
            if j - i >= 4:
                for name, addr, off, size in secs:
                    if off <= i < off + size and name == ".rodata":
                        res[addr + (i - off)] = data[i:j].decode("ascii", "replace")
                        break
            i = j
        else: i += 1
    return res

insns = []
for line in open(DIS, encoding="utf-8", errors="replace"):
    m = re.match(r"\s*([0-9a-fA-F]+):\s+(.*)$", line)
    if m: insns.append((int(m.group(1), 16), m.group(2).strip()))
sm = strings(ELF)
labels = {}
for line in open(DIS, encoding="utf-8", errors="replace"):
    m = re.match(r"^([0-9a-f]{8,16}) <([^>]+)>:\s*$", line)
    if m: labels[int(m.group(1), 16)] = m.group(2)
lab = sorted(labels.items())

def near_label(a):
    best = None
    for x, n in lab:
        if x <= a: best = (x, n)
        else: break
    return best

# collect str refs per instruction index
str_at = {}
adrp = {}
for i, (a, t) in enumerate(insns):
    m = re.match(r"adrp\s+x(\d+), 0x([0-9a-f]+)$", t)
    if m: adrp[m.group(1)] = int(m.group(2), 16); continue
    m = re.match(r"add\s+x(\d+), x(\d+), #0x([0-9a-f]+)$", t)
    if m and m.group(2) in adrp:
        va = adrp[m.group(2)] + int(m.group(3), 16)
        if va in sm: str_at[i] = sm[va]

writes = [(i, a) for i, (a, t) in enumerate(insns) if re.match(r"str\s+w[0-9]+,\s*\[x\d+, #0x1c\]", t)]
print("writes:", len(writes))
with open(OUT + "/init-attr-writes-context.txt", "w") as f:
    for i, a in writes:
        lb = near_label(a)
        ctx_strs = []
        for j in range(max(0, i - 40), min(len(insns), i + 40)):
            if j in str_at: ctx_strs.append(str_at[j])
        calls = []
        for j in range(max(0, i - 40), min(len(insns), i + 40)):
            m = re.match(r"bl\s+0x([0-9a-f]+)", insns[j][1])
            if m: calls.append(labels.get(int(m.group(1), 16), hex(int(m.group(1), 16))))
        f.write(f"=== write @0x{a:x} near <{lb[1]}>+0x{a-lb[0]:x}\n")
        f.write("   strings: " + " | ".join(sorted(set(ctx_strs))[:8]) + "\n")
        f.write("   calls:   " + " | ".join(sorted(set(calls))[:8]) + "\n\n")
print("done")

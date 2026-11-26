#!/usr/bin/env python3
"""Find attribute (offset 0x1c) copy/move patterns: ldr wX,[..,#0x1c] ... str wX,[..,#0x1c]"""
import re
DIS = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/work-disasm/init.dis.txt"
OUT = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/init-service-rootcause"

insns = []
for line in open(DIS, encoding="utf-8", errors="replace"):
    m = re.match(r"\s*([0-9a-fA-F]+):\s+(.*)$", line)
    if m:
        insns.append((int(m.group(1), 16), m.group(2).strip()))

# index loads from offset 0x1c
loads = []
for i, (a, t) in enumerate(insns):
    m = re.match(r"ldr\s+w(\d+),\s*\[x(\d+), #0x1c\]$", t)
    if m:
        loads.append((i, a, m.group(1), m.group(2)))

results = []
for i, a, rd, rn in loads:
    for j in range(i + 1, min(len(insns), i + 8)):
        aj, tj = insns[j]
        m = re.match(r"str\s+w(\d+),\s*\[x(\d+), #0x1c\]$", tj)
        if m and m.group(1) == rd:
            context = [f"{insns[k][0]:08x}: {insns[k][1]}" for k in range(i, min(len(insns), i + 9))]
            results.append((a, aj, context))
            break

with open(OUT + "/init-attr-copies.txt", "w") as f:
    f.write(f"attr load->store pairs: {len(results)}\n\n")
    for a, aj, ctx in results:
        f.write(f"=== load@0x{a:x} -> store@0x{aj:x}\n")
        for c in ctx:
            f.write("   " + c + "\n")
        f.write("\n")
print("pairs:", len(results))
print("\n".join(f"0x{a:x} -> 0x{b:x}" for a, b, _ in results))

#!/usr/bin/env python3
"""Scan H7 init disassembly for writes to Service.attribute (offset 0x1c) and map candidates."""
import re
ROOT = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09"
DIS = ROOT + "/work/userspace-audit/work-disasm/init.dis.txt"
OUT = ROOT + "/work/lead-analysis/init-service-rootcause"

insns = []
for line in open(DIS, encoding="utf-8", errors="replace"):
    m = re.match(r"\s*([0-9a-fA-F]+):\s+(.*)$", line)
    if m:
        insns.append((int(m.group(1), 16), m.group(2).strip()))

hits = []
for i, (a, t) in enumerate(insns):
    if re.match(r"str(b|h)?\s+w\d+,\s*\[x\d+, #0x1c\]$", t) or re.match(r"str(b|h)?\s+w\d+,\s*\[x\d+, #0x1c\]", t):
        ctx = insns[max(0, i - 8):i + 2]
        hits.append((a, t, ctx))

with open(OUT + "/init-attr-0x1c-writes.txt", "w") as f:
    f.write(f"total attr writes: {len(hits)}\n\n")
    for a, t, ctx in hits:
        f.write(f"=== @0x{a:x}: {t}\n")
        for ca, ct in ctx:
            f.write(f"   {ca:08x}: {ct}\n")
        f.write("\n")
print("attr writes:", len(hits))

# candidate invalid setters: writes to attr with value computed as 1 or OR 1
cand = []
for a, t, ctx in hits:
    text = "\n".join(ct for _, ct in ctx)
    if re.search(r"mov\s+w\d+, #0x1\b", text) or re.search(r"orr\s+w\d+, w\d+, #0x1\b", text) or re.search(r"bfi\s+w\d+, w\d+, #0x0, #0x1", text) or re.search(r"orr\s+w\d+, w\d+, #0x[0-9a-f]1\b", text):
        cand.append((a, t, ctx))
print("candidates with #1/bit0:", len(cand))
with open(OUT + "/init-attr-invalid-candidates.txt", "w") as f:
    for a, t, ctx in cand:
        f.write(f"=== @0x{a:x}: {t}\n")
        for ca, ct in ctx:
            f.write(f"   {ca:08x}: {ct}\n")
        f.write("\n")

# Also list orr with masks having bit0 set (any mask odd) on attribute loads nearby
extra = []
for i, (a, t) in enumerate(insns):
    m = re.match(r"orr\s+w(\d+), w(\d+), #0x([0-9a-f]+)$", t)
    if m and (int(m.group(3), 16) & 1):
        extra.append((a, t))
print("orr with odd mask:", len(extra))
with open(OUT + "/init-orr-odd-mask.txt", "w") as f:
    for a, t in extra:
        f.write(f"0x{a:x}: {t}\n")

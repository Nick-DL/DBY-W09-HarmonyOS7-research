#!/usr/bin/env python3
"""Print 4 instructions before each str to [..,#0x1c] to find register-OR setters."""
import re
DIS = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/work-disasm/init.dis.txt"
insns = []
for line in open(DIS, encoding="utf-8", errors="replace"):
    m = re.match(r"\s*([0-9a-fA-F]+):\s+(.*)$", line)
    if m:
        insns.append((int(m.group(1), 16), m.group(2).strip()))
print("=== attr writes with preceding context (looking for register-OR / variable masks) ===")
for i, (a, t) in enumerate(insns):
    if re.match(r"str\s+w[0-9]+,\s*\[x\d+, #0x1c\]$", t):
        ctx = insns[max(0, i - 4):i + 1]
        joined = " | ".join(tt for _, tt in ctx)
        marker = ""
        if re.search(r"orr\s+w\d+, w\d+, w\d+", joined) or re.search(r"ldr\s+w\d+, \[sp", joined):
            marker = "  <<< REG/VAR"
        print(f"0x{a:x}: " + joined + marker)

#!/usr/bin/env python3
import re, os, json

SRC = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/evidence/syscall-summary.txt"
REP = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/research/h7-userspace-kernel-requirements.md"

rows = {}
for line in open(SRC, encoding="utf-8", errors="replace"):
    m = re.match(r"^\s*(\d+)\s+(YES|NO)\s+(\S+)\s+(.*)$", line)
    if m:
        nr = int(m.group(1))
        rows[nr] = (m.group(2), m.group(3))
rows = dict(sorted(rows.items()))
print("rows:", len(rows))
per = (len(rows) + 3) // 4
keys = list(rows)
lines = []
for i in range(per):
    parts = []
    for c in range(4):
        idx = c * per + i
        if idx < len(keys):
            nr = keys[idx]
            ok, name = rows[nr]
            mark = "!" if ok == "NO" else " "
            parts.append(f"{nr:>3}{mark} {name:<30}")
        else:
            parts.append(" " * 36)
    lines.append(" | ".join(parts).rstrip())

block = []
block.append(f"共 **{len(rows)}** 个编号（标记 `!` 表示 DBY 4.19.157 缺失）。")
block.append("")
block.append("```")
block.append("  Nr  name                           |   Nr  name                           |   Nr  name                           |   Nr  name")
block.extend(lines)
block.append("```")
block_text = "\n".join(block)

doc = open(REP, encoding="utf-8", errors="replace").read()
if "<!-- SYSCALL_APPENDIX -->" not in doc:
    print("WARN: placeholder not found")
doc = doc.replace("<!-- SYSCALL_APPENDIX -->", block_text)
open(REP, "w", encoding="utf-8").write(doc)
print("report bytes:", os.path.getsize(REP))

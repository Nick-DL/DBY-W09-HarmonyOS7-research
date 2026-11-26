#!/usr/bin/env python3
"""Regenerate report appendix A with resolved arm64 syscall names."""
import re, os

SRC = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/evidence/syscall-summary.txt"
REP = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/research/h7-userspace-kernel-requirements.md"

# arm64 generic-table aliases not captured by the simple "#define __NR_x <digits>" parser
NAME_FIX = {
    25: "fcntl", 43: "statfs", 44: "fstatfs", 45: "truncate", 46: "ftruncate",
    62: "llseek", 71: "sendfile", 79: "newfstatat", 80: "fstat",
    222: "mmap", 223: "fadvise64",
}

rows = {}
for line in open(SRC, encoding="utf-8", errors="replace"):
    m = re.match(r"^\s*(\d+)\s+(YES|NO)\s+(\S+)\s+(.*)$", line)
    if m:
        nr = int(m.group(1))
        name = m.group(3)
        if name == "?" and nr in NAME_FIX:
            name = NAME_FIX[nr]
        rows[nr] = (m.group(2), name)
rows = dict(sorted(rows.items()))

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
block.append(f"共 **{len(rows)}** 个编号（标记 `!` 表示 DBY 4.19.157 缺失；名称按 4.19 arm64 generic 表解析，`__NR3264_*` 别名已补全）。")
block.append("")
block.append("```")
block.append("  Nr  name                           |   Nr  name                           |   Nr  name                           |   Nr  name")
block.extend(lines)
block.append("```")
block_text = "\n".join(block)

doc = open(REP, encoding="utf-8", errors="replace").read()
start_marker = "共 **"
end_marker = "\n## 附录 B"
s = doc.find(start_marker)
e = doc.find(end_marker)
if s < 0 or e < 0:
    raise SystemExit(f"markers not found s={s} e={e}")
doc = doc[:s] + block_text + doc[e:]
open(REP, "w", encoding="utf-8").write(doc)
print("rows:", len(rows), "report bytes:", os.path.getsize(REP))

#!/usr/bin/env python3
"""Analyze C5 snapshots: per-snapshot PID1 comm/mount summary + last snapshots."""
import sys, pathlib, re
p = pathlib.Path(sys.argv[1])
text = p.read_text('utf-8', 'replace')
blocks = text.split("=== MOUNTS ===")
print(f"snapshots: {len(blocks)-1}")
for idx, b in enumerate(blocks[1:]):
    comm = re.search(r"=== PID1 COMM ===\s*\n?\s*(\S+)", b)
    mnts = b.split("=== PID1 COMM ===")[0]
    lines = [l for l in mnts.splitlines() if l.strip()]
    key = " ".join(l.split()[1] for l in lines if len(l.split()) > 1)
    print(f"--- snap {idx}: comm={comm.group(1) if comm else '?'} mounts={len(lines)}")
    print("   ", key[:300])
# last snapshot mounts
last = blocks[-1]
print("=== LAST SNAPSHOT ===")
print(last[:3000])

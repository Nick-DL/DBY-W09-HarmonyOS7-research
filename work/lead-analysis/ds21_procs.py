#!/usr/bin/env python3
"""ds21: analyze PROCS snapshots (total process count + init children)."""
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds21/h7-snap-ds.txt")
b = p.read_bytes().replace(b"\x00", b"").decode("latin1", "replace")
blocks = re.findall(r"=== PROCS ===\n(.*?)(?:=== LOADAVG ===)", b, re.S)
print("PROCS snapshots:", len(blocks))
for i, blk in enumerate(blocks):
    total = re.search(r"TOTAL procs=(\d+)", blk)
    procs = re.findall(r" PID (\d+) comm=(.*?) state=(\w) ppid=(\d+)", blk)
    print(f"--- snap {i}: total={total.group(1) if total else '?'} init_children={len(procs)}")
    for pr in procs[:30]:
        print("   ", pr)
    if i < len(blocks) - 1:
        pass

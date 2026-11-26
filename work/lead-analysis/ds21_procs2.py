#!/usr/bin/env python3
"""ds21: show last PROCS sections (total procs + init children)."""
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds21/h7-snap-ds.txt")
b = p.read_bytes().replace(b"\x00", b"").decode("latin1", "replace")
idx = [m.start() for m in re.finditer(r"=== PROCS ===", b)]
print("PROCS sections:", len(idx))
for k in ([0] + list(range(max(0, len(idx) - 3), len(idx)))):
    seg = b[idx[k]: idx[k] + 2500]
    end = seg.find("=== MOUNTS ===")
    if end > 0:
        seg = seg[:end]
    print(f"\n########## PROCS section {k} ##########")
    print(seg[:2200])

#!/usr/bin/env python3
"""Inspect mount table evolution in ds41 snapshots (sandbox / system moves)."""
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds41/h7-snap-ds.txt")
b = p.read_bytes().replace(b"\x00", b"").decode("latin1", "replace")
secs = re.split(r"=== MOUNTS ===\n", b)
print("snapshot mounts sections:", len(secs) - 1)
for idx, sec in enumerate(secs[1:], start=1):
    table = sec.split("\n=== PID1 COMM")[0]
    interesting = [l for l in table.splitlines() if any(k in l for k in ["sandbox", "/usr/system", " /system", "sysro"])]
    if idx in (1, 2, 3, 4) or idx == len(secs) - 1:
        print(f"\n### snapshot {idx}: {len(interesting)} interesting mounts")
        for l in interesting[:40]:
            print("  ", l[:200])
        if idx in (2,):
            print("  --- all mounts containing 'usr' ---")
            for l in table.splitlines():
                if "usr" in l:
                    print("  ", l[:200])

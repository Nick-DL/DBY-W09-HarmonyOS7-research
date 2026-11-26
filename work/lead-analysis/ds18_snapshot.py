#!/usr/bin/env python3
"""ds18: inspect PID1 snapshot at end (status/wchan/stack, mounts)."""
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds18/h7-snap-ds.txt")
b = p.read_bytes().replace(b"\x00", b"").decode("latin1", "replace")
blocks = b.split("=== MOUNTS ===")
print("snapshots:", len(blocks) - 1)
# last snapshot
last = blocks[-1]
print("=== last snapshot (first 90 lines) ===")
for l in last.splitlines()[:90]:
    print(l[:220])

#!/usr/bin/env python3
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds64/sn64.txt")
b = p.read_bytes().replace(b"\x00", b"").decode("latin1", "replace")
secs = re.split(r"=== MOUNTS ===", b)
print("snapshots:", len(secs) - 1)
for i, sec in enumerate(secs[1:], start=1):
    if i % 8 != 1 and i < len(secs) - 20:
        continue
    w = re.search(r"=== PID1 WCHAN ===\s*(\S+)", sec)
    ch = re.findall(r"CH \d+ comm=([A-Za-z_0-9.\-]+)", sec)
    print(f"snap {i:3d} wchan={w.group(1) if w else '?':<28s} children={len(ch)} {sorted(set(ch))[:8]}")

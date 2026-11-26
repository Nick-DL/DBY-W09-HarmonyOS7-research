#!/usr/bin/env python3
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds59/h7-snap-ds.txt")
b = p.read_bytes().replace(b"\x00", b"").decode("latin1", "replace")
secs = re.split(r"=== MOUNTS ===", b)
print("sections:", len(secs) - 1)
targets = ["hilogd", "hmos_cust_carri", "watchdog_servic", "OS_FFRT"]
for i, sec in enumerate(secs[1:], start=1):
    coms = set(re.findall(r"CH \d+ comm=([A-Za-z_0-9.\-]+)", sec))
    present = []
    for t in targets:
        hit = [c for c in coms if c.startswith(t)]
        present.append(f"{t}:{'+' if hit else '-'}")
    print(f"snap {i:2d}: " + " ".join(present) + f"  (children={len(coms)})")

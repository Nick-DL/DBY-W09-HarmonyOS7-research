#!/usr/bin/env python3
"""ds20: analyze init children (services) over time."""
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds20/h7-snap-ds.txt")
b = p.read_bytes().replace(b"\x00", b"").decode("latin1", "replace")
blocks = b.split("=== MOUNTS ===")
print("snapshots:", len(blocks) - 1)
# parse children sections in each snapshot
snaps = []
for blk in blocks[1:]:
    m = re.search(r"=== CHILDREN ===\n(.*?)(?:=== LOADAVG ===|\Z)", blk, re.S)
    if not m:
        continue
    txt = m.group(1)
    pids = txt.split("\n")[0].strip()
    procs = []
    for pm in re.finditer(r"PID (\d+)\n(.*?)\n   cmd=(.*?)\n   stat=(.*?)\n", txt, re.S):
        procs.append((int(pm.group(1)), pm.group(2).strip()[:40], pm.group(3).strip()[:80], pm.group(4).strip()[:80]))
    snaps.append((pids, procs))
print("snapshots with children:", len(snaps))
if snaps:
    print("=== first children snapshot ===")
    print("pids:", snaps[0][0][:400])
    for pr in snaps[0][1][:20]:
        print("  ", pr)
    print("=== last children snapshot ===")
    print("pids:", snaps[-1][0][:400])
    for pr in snaps[-1][1][:40]:
        print("  ", pr)

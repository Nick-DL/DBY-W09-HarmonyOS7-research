#!/usr/bin/env python3
import pathlib, re
from collections import Counter
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds67/sn67.txt")
b = p.read_bytes().replace(b"\x00", b"").decode("latin1", "replace")
secs = re.split(r"=== MOUNTS ===", b)
print("snapshots:", len(secs) - 1)
allcoms = Counter()
for sec in secs[1:]:
    coms = re.findall(r"CH \d+ comm=([A-Za-z_0-9.\-]+)", sec)
    allcoms.update(coms)
print("all comms seen across snapshots:")
for k, v in allcoms.most_common(40):
    print(f"  {k}: {v}")
# last snapshot detail
last = secs[-1]
m = re.search(r"=== PID1 FDS ===(.*?)=== PID1 FDINFO ===", last, re.S)
print("\nlast snapshot PID1 fds:")
if m:
    print(m.group(1).strip()[:2500])

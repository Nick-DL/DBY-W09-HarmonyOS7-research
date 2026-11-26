#!/usr/bin/env python3
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds65/sn65.txt")
b = p.read_bytes().replace(b"\x00", b"").decode("latin1", "replace")
secs = re.split(r"=== MOUNTS ===", b)
print("snapshots:", len(secs) - 1)
# find last snapshot containing PID1 FDS
last = None
for sec in secs[1:]:
    if "=== PID1 FDS ===" in sec:
        last = sec
if not last:
    print("no fd dumps"); raise SystemExit
m = re.search(r"=== PID1 FDS ===(.*?)=== PID1 FDINFO ===", last, re.S)
print("=== PID1 FDS (last snapshot) ===")
if m:
    print(m.group(1).strip()[:4000])
m2 = re.search(r"=== PID1 FDINFO ===(.*?)(?:=== |\Z)", last, re.S)
print("\n=== PID1 FDINFO (trimmed) ===")
if m2:
    txt = m2.group(1).strip()
    print(txt[:6000])

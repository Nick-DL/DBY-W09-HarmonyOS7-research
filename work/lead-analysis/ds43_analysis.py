#!/usr/bin/env python3
"""ds43: check if masking chipset cfg dirs removed the sub-init stall."""
import pathlib, re
base = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds43")
b = (base / "43kmsg.txt").read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
ls = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
h7 = [l for l in ls if "[pid=" in l]
print("kmsg lines:", len(ls), "H7 lines:", len(h7), "last:", ts(ls[-1]))
print("\n=== H7 lines after 8s (non-kickdog) ===")
for l in h7:
    t = ts(l)
    if t < 8: continue
    if "kickdog_init" in l: continue
    i = l.find("[pid=")
    print(f"{t:7.2f} {l[i:][:210]}")
print("\n=== new process starts (StartService / pid) ===")
for l in h7:
    if any(k in l for k in ["ServiceStart", "start service", "ServiceReap", "Child process"]):
        i = l.find("[pid=")
        print(f"{ts(l):7.2f} {l[i:][:210]}")
# snapshot child summary last section
s = (base / "43snap.txt").read_bytes().replace(b"\x00", b"").decode("latin1", "replace")
blocks = re.split(r"=== CHILD_STACKS ===\n", s)
last = blocks[-1].split("=== MOUNTS ===")[0]
print("\n=== last children ===")
for l in last.splitlines():
    if l.startswith("CH "):
        print("  ", l[:190])

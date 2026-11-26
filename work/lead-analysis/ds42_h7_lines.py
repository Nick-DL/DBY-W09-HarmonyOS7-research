#!/usr/bin/env python3
"""ds42: did removing both mksandbox commands unblock service starts?"""
import pathlib, re
base = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds42")
b = (base / "42kmsg.txt").read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
ls = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
print("kmsg lines:", len(ls), "last:", ts(ls[-1]))
h7 = [l for l in ls if "[pid=" in l]
print("H7 lines:", len(h7))
for l in h7:
    t = ts(l)
    i = l.find("[pid=")
    print(f"{t:7.2f} {l[i:][:210]}")

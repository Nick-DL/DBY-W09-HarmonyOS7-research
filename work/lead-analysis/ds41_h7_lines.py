#!/usr/bin/env python3
"""Print every H7 userspace kmsg line from ds41 (init job sequence)."""
import pathlib, re
b = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds41/h7-kmsg-ds.txt").read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
ls = [l for l in b.splitlines() if "[pid=" in l]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
for l in ls:
    i = l.find("[pid=")
    print(f"{ts(l):7.2f} {l[i:][:210]}")

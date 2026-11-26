#!/usr/bin/env python3
"""ds18: all H7 userspace kmsg lines (they carry [pid=..]) with timestamps."""
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds18/h7-kmsg-ds.txt")
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
lines = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
h7 = [l for l in lines if "[pid=" in l]
print("H7 userspace kmsg lines:", len(h7))
for l in h7:
    i = l.find("[pid=")
    print(f"{ts(l):8.2f}s {l[i:i+190]}")

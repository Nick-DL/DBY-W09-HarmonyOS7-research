#!/usr/bin/env python3
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds62/k62.txt")
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
ls = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
print("=== H7 lines between 8s and 40s (non-kickdog) ===")
for l in ls:
    if "[pid=" not in l or "kickdog" in l:
        continue
    t = ts(l)
    if 8 <= t <= 40:
        i = l.find("[pid=")
        print(f"{t:8.2f} {l[i:][:200]}")
print("\n=== first 6 kickdog lines ===")
n = 0
for l in ls:
    if "kickdog" in l:
        i = l.find("[pid=")
        print(f"{ts(l):8.2f} {l[i:][:180]}")
        n += 1
        if n >= 6:
            break

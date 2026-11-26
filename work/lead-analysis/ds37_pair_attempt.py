#!/usr/bin/env python3
"""Show all DRM log lines in the first atomic pair attempt window (ds37)."""
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds37/h7-kmsg-ds.txt")
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
ls = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
# find first time "drm_atomic_check_only" appears
first = None
for l in ls:
    if "drm_atomic_check_only" in l:
        first = ts(l)
        break
print("first atomic check at:", first)
for l in ls:
    t = ts(l)
    if first is not None and first - 0.05 <= t <= first + 0.6:
        if "drm" in l or "sde" in l or "msm" in l:
            i = l.find("]")
            print(f"{t:8.3f}s {l[i+1:][:230]}")

#!/usr/bin/env python3
"""Find the atomic commit failure reason(s) right after the first check in ds37."""
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds37/h7-kmsg-ds.txt")
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
ls = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
start = 7.239
for l in ls:
    t = ts(l)
    if start <= t <= start + 0.35:
        low = l.lower()
        if any(k in low for k in ["error", "fail", "invalid", "cannot", "unsupported", "request", "check", "commit", "reject"]):
            i = l.find("]")
            print(f"{t:8.3f}s {l[i+1:][:230]}")

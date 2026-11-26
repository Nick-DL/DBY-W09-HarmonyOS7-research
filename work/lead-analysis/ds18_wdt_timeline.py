#!/usr/bin/env python3
"""ds18: watchdog bark/snarl timeline vs reset; also last 40 s of kernel log."""
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds18/h7-kmsg-ds.txt")
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
lines = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
print("lines", len(lines), "last ts", ts(lines[-1]))
print("=== bark/snarl events ===")
for l in lines:
    if "wdog_bark" in l or "wdog_snarl" in l:
        print(f"{ts(l):8.2f}s {l[l.find(']')+1:][:130]}")
print("=== last 60 lines with ts >= 170 ===")
for l in lines:
    if ts(l) >= 170:
        print(f"{ts(l):8.2f}s {l[:230]}")

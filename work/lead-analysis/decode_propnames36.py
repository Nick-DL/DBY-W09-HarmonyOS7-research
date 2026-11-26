#!/usr/bin/env python3
"""Decode ds36 drm2 prop name dump (12 chars per name)."""
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds36/h7-ds.log")
b = p.read_bytes().replace(b"\x00", b"").decode("latin1", "replace")
lines = b.splitlines()
cur_pid = None
chars = []
names = []
def flush():
    global chars
    if chars:
        s = "".join(chr(c) if 32 <= c < 127 else "" for c in chars)
        names.append((cur_pid, s))
    chars = []
seen_batches = 0
for l in lines:
    if "drm2 objprops type" in l:
        flush()
        seen_batches += 1
        print(f"\n=== batch {seen_batches}: {l.split('=')[-1].strip()} ===")
        continue
    m = re.search(r"drm2 getprop pid = (\d+)", l)
    if m:
        flush()
        cur_pid = int(m.group(1))
        continue
    m = re.search(r"drm2 nz = (\d+)", l)
    if m:
        chars.append(int(m.group(1)))
        continue
    if "drm2 nend" in l:
        flush()
flush()
for pid, s in names:
    print(f"  {pid}: {s!r}")
print("\nlooking for ACTIVE:", [n for n in names if "ACTIVE" in n[1]])

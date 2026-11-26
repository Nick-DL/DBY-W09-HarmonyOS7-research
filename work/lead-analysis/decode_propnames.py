#!/usr/bin/env python3
"""Decode drm2 property-name byte logs from the preinit ring log."""
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds35/h7-ds.log")
b = p.read_bytes().replace(b"\x00", b"").decode("latin1", "replace")
lines = b.splitlines()
cur_pid = None
chars = {}
names = []
def flush():
    global chars
    if chars:
        s = "".join(chr(chars[k]) if 32 <= chars[k] < 127 else "?" for k in sorted(chars))
        names.append((cur_pid, s))
    chars = {}
print("=== decoded prop names ===")
for l in lines:
    m = re.search(r"drm2 objprops type = (\d+)", l)
    if m:
        flush()
        print(f"\n[batch obj_type=0x{int(m.group(1)):08x}]")
        continue
    m = re.search(r"drm2 getprop pid = (\d+)", l)
    if m:
        flush()
        cur_pid = int(m.group(1))
        continue
    m = re.search(r"drm2 n(\d) = (\d+)", l)
    if m:
        chars[int(m.group(1))] = int(m.group(2))
        continue
for pid, s in names:
    print(f"  {pid}: {s}")

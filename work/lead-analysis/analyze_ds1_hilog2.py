#!/usr/bin/env python3
"""Analyze ds1 hilog dump with CR-tolerant parsing."""
import pathlib, re

OUT = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds1")
b = (OUT / "hilog.bin").read_bytes()
print(f"size={len(b)}")
print("head repr:", repr(b[:200]))
msgs = []
for m in re.finditer(rb"\[(\d+)\]\r?\n", b):
    n = int(m.group(1))
    start = m.end()
    msgs.append(b[start:start + n])
print("messages:", len(msgs))
for i, msg in enumerate(msgs):
    runs = [r.group().decode('utf-8', 'replace') for r in re.finditer(rb"[\x20-\x7e\t]{4,}", msg)]
    t = " ".join(runs)
    print(f"{i:4d} ({len(msg):3d}): {t[:300]}")

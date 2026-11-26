#!/usr/bin/env python3
"""Full analysis of ds1 run: hilog messages order, snapshots, fatal clues."""
import sys, pathlib, re

OUT = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds1")

# --- 1. hilog.bin: split messages by "[len]" markers, extract printable text
b = (OUT / "hilog.bin").read_bytes()
print(f"=== hilog.bin size={len(b)} ===")
# messages are: '[' digits ']' '\n' raw N '\n'
msgs = []
for m in re.finditer(rb"\[(\d+)\]\n", b):
    n = int(m.group(1))
    start = m.end()
    msgs.append(b[start:start + n])
print("messages:", len(msgs))
texts = []
for i, msg in enumerate(msgs):
    runs = [r.group().decode('utf-8', 'replace') for r in re.finditer(rb"[\x20-\x7e\n\t]{4,}", msg)]
    texts.append(" ".join(runs).replace("\n", " | "))
for i, t in enumerate(texts):
    print(f"{i:4d}: {t[:280]}")

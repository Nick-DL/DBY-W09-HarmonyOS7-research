#!/usr/bin/env python3
import sys
sys.path.insert(0, "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis")
from parse_hilog import parse, LEVELS, TYPES

msgs = parse("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds62/hilog.bin")
print("total:", len(msgs))
print("\n=== tags histogram ===")
from collections import Counter
c = Counter(m["tag"] for m in msgs)
for k, v in c.most_common(30):
    print(f"  {k!r}: {v}")
print("\n=== Init/PARAM/param messages (not the noisy Selinux/Forbid ones) ===")
noise = ("Selinux check", "SystemReadParam failed", "Forbid to access", "Invalid workSpace")
for m in msgs:
    if m["tag"] not in ("Init", "init", "PARAM", "param", "BEGET"):
        continue
    if any(n in m["content"] for n in noise):
        continue
    print(f"[{TYPES.get(m['type'])}/{LEVELS.get(m['level'])}] {m['tag']}: {m['content'][:220]}")

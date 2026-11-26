#!/usr/bin/env python3
import sys
sys.path.insert(0, "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis")
from parse_hilog import parse, LEVELS, TYPES
from pathlib import Path
import re

# 1) hilog parse
msgs = parse("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds64/h64.bin")
print("hilog messages:", len(msgs))
from collections import Counter
print("tags:", Counter(m["tag"] for m in msgs).most_common(20))
noise = ("Selinux check", "SystemReadParam failed", "Forbid to access", "Invalid workSpace")
print("\n=== init-related non-noise messages ===")
for m in msgs:
    if m["tag"] not in ("Init", "init", "PARAM", "BEGET"):
        continue
    if any(n in m["content"] for n in noise):
        continue
    print(f"[{TYPES.get(m['type'])}/{LEVELS.get(m['level'])}] {m['tag']}: {m['content'][:200]}")

# 2) kmsg analysis
b = Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds64/k64.txt").read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
ls = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
h7 = [l for l in ls if "[pid=" in l]
print("\nkmsg lines:", len(ls), "H7 lines:", len(h7), "last:", ts(ls[-1]))
print("SAMGR:", sum(1 for l in ls if "SAMGR" in l), "ServiceStart:", sum(1 for l in ls if "ServiceStart" in l))
print("\n=== H7 lines after 10s (non-kickdog) ===")
n = 0
for l in h7:
    if "kickdog" in l:
        continue
    t = ts(l)
    if t < 10:
        continue
    print(f"{t:8.2f} {l[l.find('[pid='):][:190]}")
    n += 1
    if n >= 50:
        break

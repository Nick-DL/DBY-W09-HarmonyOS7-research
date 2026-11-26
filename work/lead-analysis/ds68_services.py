#!/usr/bin/env python3
import pathlib, re
base = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds68")
b = (base / "68_h7-kmsg-ds.txt").read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
ls = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
print("=== ServiceStart / ServiceReap / child exit lines ===")
for l in ls:
    if any(k in l for k in ["ServiceStart", "ServiceReap", "Child process", "start service", "ServiceWarning"]):
        print(f"{ts(l):8.2f} {l[l.find(']')+1:][:200]}")
print("\n=== lines around param set time (35-60s) mentioning bootevent/boot-service ===")
for l in ls:
    t = ts(l)
    if 30 <= t <= 80 and any(k in l.lower() for k in ["bootevent", "boot-service", "trigger", "job ", "init finish"]):
        print(f"{t:8.2f} {l[l.find(']')+1:][:200]}")
# children across snapshots
s = (base / "68_h7-snap-ds.txt").read_bytes().replace(b"\x00", b"").decode("latin1", "replace")
from collections import Counter
c = Counter(re.findall(r"CH \d+ comm=([A-Za-z_0-9.\-]+)", s))
print("\n=== children comms across snapshots ===")
for k, v in c.most_common(30):
    print(f"  {k}: {v}")

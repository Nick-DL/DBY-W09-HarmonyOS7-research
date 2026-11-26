#!/usr/bin/env python3
import pathlib, re, collections
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds62/k62.txt")
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
ls = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
h7 = [l for l in ls if "[pid=" in l]
print("kmsg lines:", len(ls), "H7 lines:", len(h7), "last:", ts(ls[-1]))
buckets = collections.Counter()
for l in h7:
    buckets[int(ts(l) // 20) * 20] += 1
print("H7 lines per 20s:", dict(sorted(buckets.items())))
print("\n=== H7 lines (non-kickdog) first 60 ===")
n = 0
for l in h7:
    if "kickdog" in l:
        continue
    i = l.find("[pid=")
    print(f"{ts(l):8.2f} {l[i:][:190]}")
    n += 1
    if n >= 60:
        break
print("\n=== kickdog count:", sum(1 for l in h7 if 'kickdog' in l))

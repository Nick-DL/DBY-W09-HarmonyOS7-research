#!/usr/bin/env python3
"""ds39: H7 init activity timeline, service failures, SELinux denials."""
import pathlib, re, collections
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds39/h7-kmsg-ds.txt")
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
ls = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
print("lines:", len(ls), "last ts:", ts(ls[-1]))
h7 = [l for l in ls if "[pid=" in l]
print("H7 kmsg lines:", len(h7))
buckets = collections.Counter()
for l in h7:
    buckets[int(ts(l) // 10) * 10] += 1
print("H7 lines per 10s:", dict(sorted(buckets.items())))
print()
print("=== SELinux/avc denials ===")
avc = [l for l in ls if "avc:" in l or "selinux" in l.lower()]
print("count:", len(avc))
for l in avc[:12]:
    print("  ", l[l.find(']') + 1:][:200])
print()
print("=== H7 init lines after 30s (non-kickdog) ===")
n = 0
for l in h7:
    t = ts(l)
    if t < 30:
        continue
    if "kickdog" in l:
        continue
    print(f"{t:8.2f}s {l[l.find('[pid='):][:220]}")
    n += 1
    if n >= 80:
        break
print()
print("=== service-ish lines ===")
for l in h7:
    if any(k in l for k in ["Service", "service", "start", "Start", "exec", "Exec", "fork", "sub init"]):
        print(f"{ts(l):8.2f}s {l[l.find('[pid='):][:220]}")

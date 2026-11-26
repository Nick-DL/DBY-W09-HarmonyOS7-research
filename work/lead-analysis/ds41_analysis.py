#!/usr/bin/env python3
"""ds41: did H7 init progress past the 40s stall after skipping mksandbox chipset?"""
import pathlib, re, collections
base = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds41")
b = (base / "h7-kmsg-ds.txt").read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
ls = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
print("kmsg lines:", len(ls), "last ts:", ts(ls[-1]))

h7 = [l for l in ls if "[pid=" in l]
print("H7 userspace lines:", len(h7))
buckets = collections.Counter()
for l in h7:
    buckets[int(ts(l) // 10) * 10] += 1
print("H7 lines/10s:", dict(sorted(buckets.items())))

print("\n=== H7 lines after 35s (first 120) ===")
n = 0
for l in h7:
    t = ts(l)
    if t < 35: continue
    print(f"{t:8.2f}s {l[l.find('[pid='):][:220]}")
    n += 1
    if n >= 120: break

print("\n=== top repeated kernel messages (spam source) ===")
cnt = collections.Counter()
for l in ls:
    i = l.find("]")
    key = l[i+1:][:80] if i >= 0 else l[:80]
    if "pid=" in key: continue
    cnt[key] += 1
for k, c in cnt.most_common(15):
    print(f"  {c:6d}  {k}")

# child summary from snap
s = (base / "h7-snap-ds.txt").read_bytes().replace(b"\x00", b"").decode("latin1", "replace")
blocks = re.split(r"=== CHILD_STACKS ===\n", s)
print("\n=== last CHILD_STACKS snapshot ===")
last = blocks[-1].split("=== MOUNTS ===")[0]
for l in last.splitlines():
    if l.startswith(("CH ", "TOTAL", "procs")):
        print("  ", l[:190])

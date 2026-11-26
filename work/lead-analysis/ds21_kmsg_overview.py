#!/usr/bin/env python3
"""ds21 kmsg overview: H7 userspace lines, service mentions, exit logs."""
import pathlib, re, collections
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds21/h7-kmsg-ds.txt")
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
lines = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
print("lines", len(lines), "last ts", ts(lines[-1]))
h7 = [l for l in lines if "[pid=" in l]
print("H7 [pid=] lines:", len(h7))
# counts of H7 lines per 20s bucket
buckets = collections.Counter()
for l in h7:
    buckets[int(ts(l) // 20) * 20] += 1
print("H7 line buckets (s:count):", dict(sorted(buckets.items())))
# messages not kickdog
nonkick = [l for l in h7 if "kickdog" not in l and "hungtask" not in l]
print("non-kickdog H7 lines:", len(nonkick))
for l in nonkick[:80]:
    i = l.find("[pid=")
    print(f"{ts(l):8.2f}s {l[i:i+200]}")
print("--- keyword counts in all lines:")
for kw in ["hilogd", "Child process", "exit", "SIGCHLD", "service", "crash", "tombstone", "coredump"]:
    print(f"  {kw}: {sum(1 for l in lines if kw in l)}")

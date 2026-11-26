#!/usr/bin/env python3
"""ds21: why do H7 services die? Extract init's child-exit logs from kmsg."""
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds21/h7-kmsg-ds.txt")
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
lines = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
pat = re.compile(r"Child process|SIGCHLD|SIGSEGV|SIGABRT|SIGBUS|SIGILL|ServiceReap|service exit|Exit code|exit with|segfault", re.I)
hits = [l for l in lines if pat.search(l)]
print("hits:", len(hits))
for l in hits[:200]:
    i = l.find("[pid=")
    print(f"{ts(l):8.2f}s {l[i:] if i>=0 else l[:200]}"[:230])

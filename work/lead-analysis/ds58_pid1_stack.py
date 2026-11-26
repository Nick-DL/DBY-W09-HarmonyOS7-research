#!/usr/bin/env python3
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds58/h7-snap-ds.txt")
b = p.read_bytes().replace(b"\x00", b"").decode("latin1", "replace")
# snapshot sections separated by "=== MOUNTS ==="
secs = re.split(r"=== MOUNTS ===", b)
print("sections:", len(secs))
for idx in [1, 2, 3, len(secs) - 2, len(secs) - 1]:
    if idx < 1 or idx >= len(secs):
        continue
    sec = secs[idx]
    wchan = re.search(r"=== PID1 WCHAN ===\s*(\S+)", sec)
    stack = re.search(r"=== PID1 KSTACK ===(.*?)=== PID1 STATUS ===", sec, re.S)
    print(f"\n--- snapshot {idx}: wchan={wchan.group(1) if wchan else '?'}")
    if stack:
        for line in stack.group(1).splitlines()[:8]:
            if line.strip():
                print("   ", line.strip()[:160])

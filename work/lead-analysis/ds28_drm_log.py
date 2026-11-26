#!/usr/bin/env python3
"""ds28: extract DRM/SDE debug lines from big kmsg (loglevel raised)."""
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds28/h7-kmsg-ds.txt")
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
lines = [l for l in b.splitlines() if l.strip()]
print("lines:", len(lines))
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
kw = ["sde", "dsi", "drm", "frame done", "timeout", "underflow", "atomic",
      "commit", "vsync", "wait4", "CRC", "mismatch"]
for pat in kw:
    hits = [l for l in lines if pat.lower() in l.lower()]
    print(f"=== {pat}: {len(hits)}")
    shown = 0
    for l in hits:
        if shown >= 10: break
        s = l[l.find(']') + 1:][:210]
        print(f"  {ts(l):8.2f}s {s}")
        shown += 1

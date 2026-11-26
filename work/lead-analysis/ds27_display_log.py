#!/usr/bin/env python3
"""Inspect ds27 kernel log for DSI/SDE display errors or partial-update hints."""
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds27/h7-kmsg-ds.txt")
if not p.exists():
    print("no kmsg file"); raise SystemExit
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
lines = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
print("lines:", len(lines))
kw = ["dsi", "sde", "mdss", "panel", "backlight", "frame", "tear", "underflow",
      "cmd mode", "command", "rdump", "vsync", "esync", "error", "Error", "fail", "Fail"]
seen = set()
for pat in kw:
    hits = [l for l in lines if pat in l]
    print(f"=== {pat}: {len(hits)}")
    for l in hits[:6]:
        s = l[l.find(']') + 1:][:200]
        print(f"  {ts(l):8.2f}s {s}")

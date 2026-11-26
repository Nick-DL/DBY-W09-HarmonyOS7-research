#!/usr/bin/env python3
"""ds28: find real DSI/SDE errors after our commit (t>5s)."""
import pathlib, re, collections
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds28/h7-kmsg-ds.txt")
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
lines = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
late = [l for l in lines if ts(l) > 5]
print("lines after 5s:", len(late))
pats = ["msm-dsi-warn", "msm-dsi-error", "SDE_ERROR", "sde-error", "err:", "failed",
        "timeout", "underflow", "fifo", "Error status = 0x1", "Error status = 0x2",
        "Error status = 0x4", "Error status = 0x8", "ack=0x1", "timeout=0x1",
        "fatal", "overflow", "underrun", "PP", "frame_done"]
for pat in pats:
    hits = [l for l in late if pat.lower() in l.lower()]
    print(f"=== {pat}: {len(hits)}")
    for l in hits[:8]:
        s = l[l.find(']') + 1:][:210]
        print(f"  {ts(l):8.2f}s {s}")
# distinct error status values
vals = collections.Counter()
for l in late:
    for m in re.finditer(r"Error status = (0x[0-9a-f]+), phy=(0x[0-9a-f]+), fifo=(0x[0-9a-f]+)", l):
        vals[(m.group(1), m.group(2), m.group(3))] += 1
print("error status triples:", dict(vals))

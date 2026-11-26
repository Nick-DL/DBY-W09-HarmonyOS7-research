#!/usr/bin/env python3
"""ds28: extract display timing / mode details + DSI errors from big kmsg."""
import pathlib, re, collections
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds28/h7-kmsg-ds.txt")
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
lines = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
print("lines:", len(lines))
# mode lines
for pat in ["MODE:", "vtotal=", "hdisplay", "vtotal", "DSI_: ", "timing", "fps"]:
    hits = [l for l in lines if pat in l]
    print(f"=== {pat}: {len(hits)}")
    seen = set()
    for l in hits:
        s = l[l.find(']') + 1:][:200]
        if s in seen: continue
        seen.add(s)
        print(f"  {ts(l):8.2f}s {s}")
        if len(seen) > 14: break
# vtotal value distribution
vals = collections.Counter()
for l in lines:
    for m in re.finditer(r"vtotal=(\d+)", l):
        vals[m.group(1)] += 1
print("vtotal values:", dict(vals))
# dsi error status lines
errs = [l for l in lines if "error_status" in l or "err" in l.lower() and ("dsi" in l.lower())]
print("dsi error-ish lines:", len(errs))
for l in errs[:20]:
    print(f"  {ts(l):8.2f}s {l[l.find(']')+1:][:200]}")

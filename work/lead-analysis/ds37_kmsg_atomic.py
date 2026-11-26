#!/usr/bin/env python3
"""Search ds37 kernel log for DRM atomic-check error details."""
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds37/h7-kmsg-ds.txt")
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
ls = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
print("total lines:", len(ls))
pats = ["atomic_check", "drm_atomic", "invalid", "failed", "zpos", "SDE_ERROR",
        "sde_plane", "drm_crtc", "connector", "sde_crtc"]
for pat in pats:
    hits = [l for l in ls if pat in l]
    print(f"=== {pat}: {len(hits)}")
    for l in hits[:6]:
        i = l.find("]")
        print(f"  {ts(l):7.2f}s {l[i+1:][:190]}")

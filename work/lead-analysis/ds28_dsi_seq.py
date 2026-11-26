#!/usr/bin/env python3
"""ds28: inspect DSI error handling sequences and fifo/underrun details."""
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds28/h7-kmsg-ds.txt")
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
lines = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1

print("=== lines around 7.60-7.75s (DSI error handling) ===")
for l in lines:
    t = ts(l)
    if 7.55 <= t <= 7.75:
        s = l[l.find(']') + 1:][:220]
        print(f"  {t:8.3f}s {s}")
print()
print("=== any 'underrun' actual events (not registration) ===")
for l in lines:
    if "underrun" in l and "registered irq" not in l:
        print(f"  {ts(l):8.2f}s {l[l.find(']')+1:][:200]}")
print()
print("=== lines around first 'failed to find rsvp' (5.85-5.95) ===")
for l in lines:
    t = ts(l)
    if 5.85 <= t <= 5.95:
        s = l[l.find(']') + 1:][:220]
        print(f"  {t:8.3f}s {s}")
print()
print("=== search SDE warning/error macros ===")
for pat in ["SDE_WARN", "SDE_DEBUG", "sde_encoder_phys_vid", "frame done", "vsync timeout",
            "wait_for_commit", "commit done", "crtc_commit"]:
    hits = [l for l in lines if pat in l]
    print(f"--- {pat}: {len(hits)}")
    for l in hits[:4]:
        print(f"  {ts(l):8.2f}s {l[l.find(']')+1:][:200]}")

#!/usr/bin/env python3
"""Search recovery kernel logs for continuous-splash / framebuffer setup hints."""
import pathlib, re
for tag in ["ds24", "ds21"]:
    p = pathlib.Path(f"/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-{tag}/h7-kmsg-ds.txt")
    if not p.exists():
        continue
    b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
    lines = [l for l in b.splitlines() if l.strip()]
    print(f"##### {tag}: {len(lines)} lines")
    for pat in ["splash", "logo", "cont_splash", "fb0", "reserved", "sde", "panel", "backlight"]:
        hits = [l for l in lines if pat in l.lower()]
        print(f"--- {pat}: {len(hits)}")
        for l in hits[:6]:
            print("   ", l[:210])

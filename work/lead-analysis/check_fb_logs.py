#!/usr/bin/env python3
"""Check whether the recovery kernel registered a framebuffer / display nodes."""
import pathlib, re
for tag in ["ds21", "ds19"]:
    p = pathlib.Path(f"/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-{tag}/h7-kmsg-ds.txt")
    if not p.exists():
        continue
    b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
    lines = [l for l in b.splitlines() if l.strip()]
    print(f"##### {tag}: {len(lines)} lines")
    for pat in ["fb0", "framebuffer", "vfb", "lcd_kit", "msm_fb", "graphics", "drm", "dsi"]:
        hits = [l for l in lines if pat in l]
        print(f"--- {pat}: {len(hits)}")
        for l in hits[:8]:
            print("   ", l[:220])

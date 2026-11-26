#!/usr/bin/env python3
"""Patch make_mocks.py palette to opaque card colors (UTF-8 safe)."""
from pathlib import Path
p = Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui/tools/make_mocks.py")
t = p.read_text(encoding="utf-8")
old = """    if luminance(im) > 140:
        return BLACK, GRAY, (0, 0, 0, 18), (0, 0, 0, 40)
    return WHITE, (235, 235, 235, 235), (255, 255, 255, 70), (255, 255, 255, 120)"""
new = """    if luminance(im) > 140:
        return BLACK, GRAY, (255, 255, 255), (205, 210, 220)
    return WHITE, (225, 225, 225), (38, 48, 66), (95, 105, 125)"""
if old in t:
    t = t.replace(old, new)
    p.write_text(t, encoding="utf-8")
    print("patched palette")
else:
    # fallback: regenerate lines by regex
    import re
    t = re.sub(r"if luminance\(im\) > 140:\n        return BLACK, GRAY,.*?\n    return WHITE,.*?\n",
               new + "\n", t, count=1, flags=re.S)
    p.write_text(t, encoding="utf-8")
    print("patched palette via regex")
print("check:", "205, 210, 220" in p.read_text(encoding="utf-8"))

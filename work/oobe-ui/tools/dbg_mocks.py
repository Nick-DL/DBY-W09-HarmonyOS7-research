#!/usr/bin/env python3
from pathlib import Path
from PIL import Image
root = Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui")
p = root / "assets/images/canvas/oobe-ball-bg.png"
im = Image.open(p).convert("L").resize((64, 64))
print("ball-bg lum:", sum(im.getdata()) / 4096.0)
m = root / "assets/mocks/oobe-mock-02-language-1600x2560.png"
print("mock exists:", m.exists(), "mtime:", m.stat().st_mtime if m.exists() else None)
im2 = Image.open(m).convert("RGB")
# sample pixel inside first card: card at x=(1600-720)/2=440, y=520; center ~ (800,600)
print("card pixel (800,600):", im2.getpixel((800, 600)))
print("bg pixel (100,100):", im2.getpixel((100, 100)))

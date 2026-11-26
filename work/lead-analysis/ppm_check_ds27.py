#!/usr/bin/env python3
"""Convert ds27 snapshot and report key pixel colors to detect geometry issues."""
import pathlib
from PIL import Image
src = pathlib.Path(r"D:\MatePad11\HarmonyOS7-DBY-W09\outputs\candidate-h7-ds27\fb-snap.ppm")
img = Image.open(src).convert("RGB")
print("size:", img.size)
w, h = img.size
pts = {
    "TL(10,10)": (10, 10),
    "TC(w/2,10)": (w // 2, 10),
    "TR(w-10,10)": (w - 10, 10),
    "ML(10,h/2)": (10, h // 2),
    "MC": (w // 2, h // 2),
    "MR(w-10,h/2)": (w - 10, h // 2),
    "BL(10,h-10)": (10, h - 10),
    "BC": (w // 2, h - 10),
    "BR": (w - 10, h - 10),
}
for name, (x, y) in pts.items():
    print(f"  {name}: {img.getpixel((x, y))}")
img.save(src.with_suffix(".png"))
prev = img.resize((w // 2, h // 2), Image.LANCZOS)
prev.save(src.with_name("fb-snap-preview.png"))
print("saved png")

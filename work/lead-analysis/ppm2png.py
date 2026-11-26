#!/usr/bin/env python3
"""Convert the on-device fb-snap.ppm to PNG for inspection."""
import pathlib
from PIL import Image

src = pathlib.Path(r"D:\MatePad11\HarmonyOS7-DBY-W09\outputs\candidate-h7-ds23\fb-snap.ppm")
dst = src.with_suffix(".png")
img = Image.open(src)
print("size:", img.size, "mode:", img.mode)
img.save(dst)
print("wrote", dst, dst.stat().st_size)
# also save a half-size preview
prev = img.resize((img.width // 2, img.height // 2))
prev_path = src.with_name("fb-snap-preview.png")
prev.save(prev_path)
print("preview", prev_path, prev_path.stat().st_size)

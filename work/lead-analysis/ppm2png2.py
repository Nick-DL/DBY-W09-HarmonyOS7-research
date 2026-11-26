#!/usr/bin/env python3
"""Convert ds26 fb snapshot to PNG and a downscaled preview."""
import pathlib
from PIL import Image
src = pathlib.Path(r"D:\MatePad11\HarmonyOS7-DBY-W09\outputs\candidate-h7-ds26\fb-snap.ppm")
img = Image.open(src)
print("size:", img.size)
dst = src.with_suffix(".png"); img.save(dst)
prev = img.resize((img.width // 2, img.height // 2), Image.LANCZOS)
prev_path = src.with_name("fb-snap-preview.png"); prev.save(prev_path)
print("wrote", dst, dst.stat().st_size, prev_path, prev_path.stat().st_size)

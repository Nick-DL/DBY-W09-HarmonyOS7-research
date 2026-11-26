#!/usr/bin/env python3
"""Generate an 8x16 ASCII bitmap font (chars 32..126) as a C header."""
import sys, pathlib
try:
    from PIL import Image, ImageDraw, ImageFont
except Exception as e:
    print("NO PIL:", e)
    sys.exit(1)

font_candidates = [
    "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf",
    "/usr/share/fonts/truetype/liberation/LiberationMono-Regular.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
]
font_path = None
for c in font_candidates:
    if pathlib.Path(c).exists():
        font_path = c
        break
print("font:", font_path)
if not font_path:
    sys.exit(2)

font = ImageFont.truetype(font_path, 15)
out = []
for code in range(32, 127):
    ch = chr(code)
    img = Image.new("L", (8, 16), 0)
    d = ImageDraw.Draw(img)
    # draw with small offset to fit
    d.text((0, -2), ch, fill=255, font=font)
    rows = []
    for y in range(16):
        val = 0
        for x in range(8):
            if img.getpixel((x, y)) > 96:
                val |= 0x80 >> x
        rows.append(val)
    out.append((code, rows))

hdr = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/font8x16.h")
with hdr.open("w") as f:
    f.write("/* generated 8x16 font, chars 32..126, one byte per row (MSB=left) */\n")
    f.write("static const unsigned char font8x16[95][16] = {\n")
    for code, rows in out:
        f.write("  { " + ", ".join(f"0x{b:02x}" for b in rows) + " }, /* %d */\n" % code)
    f.write("};\n")
print("wrote", hdr)

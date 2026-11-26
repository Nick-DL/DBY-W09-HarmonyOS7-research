#!/usr/bin/env python3
"""Build a minimal H7 bootpic.zip (PNG sequence) for the lab boot animation.

The H7 BootPicturePlayer walks every non-directory zip entry, decodes each one
with Skia (PNG/JPEG), sorts by file name and draws them in order scaled into a
square centred on the panel. A single solid frame is enough to prove the draw
path, but two frames with a moving bar also prove frame advancement.

No third-party modules are used: PNG chunks are written by hand with zlib.
"""

from __future__ import annotations

import struct
import zlib
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "work/bootanimation-donor/bootpic-lab.zip"
SIZE = 320


def png_bytes(pixels: list[list[tuple[int, int, int]]]) -> bytes:
    height = len(pixels)
    width = len(pixels[0])
    raw = bytearray()
    for row in pixels:
        raw.append(0)  # filter type 0
        for r, g, b in row:
            raw.extend((r, g, b))

    def chunk(kind: bytes, payload: bytes) -> bytes:
        body = kind + payload
        return (
            struct.pack(">I", len(payload))
            + body
            + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)
        )

    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", header)
        + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
        + chunk(b"IEND", b"")
    )


def frame(background: tuple[int, int, int], bar_y: int) -> list[list[tuple[int, int, int]]]:
    rows = []
    for y in range(SIZE):
        row = []
        for x in range(SIZE):
            inside_bar = bar_y <= y < bar_y + 40 and 20 <= x < SIZE - 20
            border = x < 6 or y < 6 or x >= SIZE - 6 or y >= SIZE - 6
            row.append((255, 255, 255) if (inside_bar or border) else background)
        rows.append(row)
    return rows


def main() -> None:
    frames = [
        ("pic00.png", frame((20, 30, 90), 40), 0),
        ("pic01.png", frame((20, 30, 90), 140), 1),
        ("pic02.png", frame((20, 90, 40), 240), 2),
        ("pic03.png", frame((90, 30, 40), 240), 3),
    ]
    with zipfile.ZipFile(OUTPUT, "w", zipfile.ZIP_DEFLATED) as archive:
        for name, pixels, _ in frames:
            archive.writestr(name, png_bytes(pixels))
    print(OUTPUT)
    print(f"entries={len(frames)} size={OUTPUT.stat().st_size}")


if __name__ == "__main__":
    main()
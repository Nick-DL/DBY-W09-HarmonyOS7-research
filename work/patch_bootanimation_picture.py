#!/usr/bin/env python3
"""Force BootAnimation onto its picture (bootpic.zip) path - lab patch only.

Why: on the DBY lab there is no media service, so BootAnimation's default video
path stalls in AVCodecClient and never reaches surface draw. The picture path is
self-contained: it extracts the RSSurface from the surface node and draws PNG
frames with the H7 drawing/canvas stack, which is exactly the code path we need
to prove a real H7 system component can put pixels on the panel.

Patch target: BootAnimationOperation::IsBootVideoEnabled(BootAnimationConfig
const&) - file offset 0x15bc0 (VA 0x16bc0, .text maps VA-0x1000), first
instruction `ldrb w8, [x1, #48]` (videoDefaultPath length). Replacing the entry
with `mov w0, #0; ret` makes the function report "video disabled", so
StartEventHandler schedules PlaySound + PlayPicture instead of PlayVideo.

Scope: private lab copy under work/ only. The device's own bootanimation is
untouched.
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "work/bootanimation-donor/bootanimation-skip-rs-wait"
OUTPUT = ROOT / "work/bootanimation-donor/bootanimation-picture"
MANIFEST = ROOT / "outputs/reports/H7-BOOTANIMATION-PICTURE-PATCH.json"

VA = 0x16BC0
FILE_OFFSET = VA - 0x1000
ORIGINAL = bytes.fromhex("28c04039")  # ldrb w8, [x1, #48]
REPLACEMENT = bytes.fromhex("00008052c0035fd6")  # mov w0, #0 ; ret


def main() -> None:
    data = bytearray(SOURCE.read_bytes())
    source_hash = hashlib.sha256(data).hexdigest()
    actual = bytes(data[FILE_OFFSET : FILE_OFFSET + 4])
    if actual != ORIGINAL:
        raise SystemExit(f"unexpected bytes at 0x{FILE_OFFSET:x}: {actual.hex()}")
    data[FILE_OFFSET : FILE_OFFSET + len(REPLACEMENT)] = REPLACEMENT
    OUTPUT.write_bytes(data)
    record = {
        "source": str(SOURCE.relative_to(ROOT)).replace("\\", "/"),
        "source_sha256": source_hash,
        "output": str(OUTPUT.relative_to(ROOT)).replace("\\", "/"),
        "output_sha256": hashlib.sha256(data).hexdigest(),
        "function": "BootAnimationOperation::IsBootVideoEnabled",
        "va": f"0x{VA:x}",
        "file_offset": f"0x{FILE_OFFSET:x}",
        "original_bytes": ORIGINAL.hex(),
        "replacement_bytes": REPLACEMENT.hex(),
        "effect": "video path disabled -> PlayPicture(bootpic.zip) path",
        "scope": "private lab copy only; device bootanimation untouched",
    }
    MANIFEST.write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")
    print(record["output_sha256"])


if __name__ == "__main__":
    main()
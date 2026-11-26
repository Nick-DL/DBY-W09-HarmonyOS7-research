#!/usr/bin/env python3
"""Redirect BootPicturePlayer's default bootpic path to /bootpic.zip (lab only).

The shipped default is "/system/etc/graphic/bootpic.zip", but in the lab the
chroot /system/etc tree is a root-owned staging directory we cannot add entries
to, and this BootAnimation build ignores the cust.bootanimation.pics parameter
(it only parses the EDM config JSON). Shortening the constant to "/bootpic.zip"
lets the picture player open a zip we control at the chroot root, without
touching the device installation.

Source: work/bootanimation-donor/bootanimation-picture (already patched to force
the picture path). .rodata maps VA == file offset, string at 0x8805.
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "work/bootanimation-donor/bootanimation-picture"
OUTPUT = ROOT / "work/bootanimation-donor/bootanimation-picture-labpath"
MANIFEST = ROOT / "outputs/reports/H7-BOOTANIMATION-PICHPATH-PATCH.json"

OFFSET = 0x8805
ORIGINAL = b"/system/etc/graphic/bootpic.zip\x00"
REPLACEMENT = b"/bootpic.zip\x00"


def main() -> None:
    data = bytearray(SOURCE.read_bytes())
    source_hash = hashlib.sha256(data).hexdigest()
    actual = bytes(data[OFFSET : OFFSET + len(ORIGINAL)])
    if actual != ORIGINAL:
        raise SystemExit(f"unexpected string at 0x{OFFSET:x}: {actual!r}")
    padded = REPLACEMENT + b"\x00" * (len(ORIGINAL) - len(REPLACEMENT))
    data[OFFSET : OFFSET + len(ORIGINAL)] = padded
    OUTPUT.write_bytes(data)
    record = {
        "source": str(SOURCE.relative_to(ROOT)).replace("\\", "/"),
        "source_sha256": source_hash,
        "output": str(OUTPUT.relative_to(ROOT)).replace("\\", "/"),
        "output_sha256": hashlib.sha256(data).hexdigest(),
        "constant": "kBootPicZipPath (BootPicturePlayer default)",
        "file_offset": f"0x{OFFSET:x}",
        "original": ORIGINAL.decode("latin-1").rstrip("\x00"),
        "replacement": REPLACEMENT.decode("latin-1").rstrip("\x00"),
        "why": "chroot /system/etc is not writable in the lab; param cust.bootanimation.pics is ignored by this build",
        "scope": "private lab copy only",
    }
    MANIFEST.write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")
    print(record["output_sha256"])


if __name__ == "__main__":
    main()
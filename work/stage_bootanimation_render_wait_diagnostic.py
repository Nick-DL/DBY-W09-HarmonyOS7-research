#!/usr/bin/env python3
"""Skip BootAnimation's RenderService polling loop for a lab-only frame test.

The client's independent SA 10 probe already reaches the non-null branch in
the same private namespace. This copy bypasses only the redundant wait loop so
the existing client can proceed to surface setup and compositor submission.
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "work/bootanimation-donor/bootanimation"
OUTPUT = ROOT / "work/bootanimation-donor/bootanimation-skip-rs-wait"
MANIFEST = ROOT / "outputs/reports/H7-BOOTANIMATION-SKIP-RS-WAIT-MANIFEST.json"

SOURCE_SHA256 = "f019c8fbf7a263d5e4f0e6440e206bcb40b622964065b75b9da383535ba5910b"
PATCH_OFFSET = 0x1266C
ORIGINAL = bytes.fromhex("64000094")  # bl 0x137fc
REPLACEMENT = bytes.fromhex("1f2003d5")  # nop


def main() -> None:
    data = bytearray(SOURCE.read_bytes())
    source_hash = hashlib.sha256(data).hexdigest()
    if source_hash != SOURCE_SHA256:
        raise SystemExit(f"unexpected BootAnimation SHA256: {source_hash}")
    actual = bytes(data[PATCH_OFFSET : PATCH_OFFSET + 4])
    if actual != ORIGINAL:
        raise SystemExit(
            f"unexpected instruction at 0x{PATCH_OFFSET:x}: {actual.hex()}"
        )
    data[PATCH_OFFSET : PATCH_OFFSET + 4] = REPLACEMENT
    OUTPUT.write_bytes(data)
    output_hash = hashlib.sha256(data).hexdigest()
    MANIFEST.write_text(
        json.dumps(
            {
                "kind": "laboratory-only BootAnimation wait diagnostic",
                "source": str(SOURCE),
                "source_sha256": source_hash,
                "output": str(OUTPUT),
                "output_sha256": output_hash,
                "file_offset": f"0x{PATCH_OFFSET:x}",
                "original": ORIGINAL.hex(),
                "replacement": REPLACEMENT.hex(),
                "scope": (
                    "Skips only the BootAnimation Start call to the RenderService "
                    "polling loop. The client still uses the real SAMgr query, "
                    "client APIs, RenderService, composer VDI, and buffers."
                ),
            },
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    print(f"source={source_hash}")
    print(f"output={output_hash}")


if __name__ == "__main__":
    main()

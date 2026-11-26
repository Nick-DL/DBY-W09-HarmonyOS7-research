#!/usr/bin/env python3
"""Insert a lab breakpoint right after BootAnimation's ExtractRSSurface call.

BootAnimationOperation::InitRsSurface() does:

    rsSurface_ = Rosen::RSSurfaceExtractor::ExtractRSSurface(rsSurfaceNode_);

and bails out ("rsSurface is nullptr") before ever calling RequestFrame if the
call returns an empty sptr. With hilog dict-style messages unreadable in the
lab, the cheapest way to see the value is a breakpoint at the instruction after
the call (VA 0x17018) and read x0 in the tracer log.

The file keeps every earlier lab patch (picture path + /bootpic.zip constant).
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "work/bootanimation-donor/bootanimation-picture-labpath"
OUTPUT = ROOT / "work/bootanimation-donor/bootanimation-bp-extract"
MANIFEST = ROOT / "outputs/reports/H7-BOOTANIMATION-BP-EXTRACT.json"

VA = 0x17018                     # add x19, x19, #0xc0 (first insn after bl)
FILE_OFFSET = VA - 0x1000
ORIGINAL = bytes.fromhex("73020391")     # add x19, x19, #0xc0
BRK = bytes.fromhex("000020d4")


def main() -> None:
    data = bytearray(SOURCE.read_bytes())
    source_hash = hashlib.sha256(data).hexdigest()
    actual = bytes(data[FILE_OFFSET : FILE_OFFSET + 4])
    if actual != ORIGINAL:
        raise SystemExit(f"unexpected bytes at 0x{FILE_OFFSET:x}: {actual.hex()}")
    data[FILE_OFFSET : FILE_OFFSET + 4] = BRK
    OUTPUT.write_bytes(data)
    record = {
        "source": str(SOURCE.relative_to(ROOT)).replace("\\", "/"),
        "source_sha256": source_hash,
        "output": str(OUTPUT.relative_to(ROOT)).replace("\\", "/"),
        "output_sha256": hashlib.sha256(data).hexdigest(),
        "site": "BootAnimationOperation::InitRsSurface, first instruction after ExtractRSSurface",
        "va": f"0x{VA:x}",
        "file_offset": f"0x{FILE_OFFSET:x}",
        "original_bytes": ORIGINAL.hex(),
        "tracer_word": "0x91030273",
        "observation": "x0 = returned sptr<RSSurface> pointer (0 means nullptr)",
        "scope": "private lab copy only",
    }
    MANIFEST.write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")
    print(record["output_sha256"])


if __name__ == "__main__":
    main()
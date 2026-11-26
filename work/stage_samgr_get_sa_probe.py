#!/usr/bin/env python3
"""Observe GetSystemAbilityInner's object lookup result (normal Get path)."""

from __future__ import annotations

import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "work/composer-probe-root/system/bin/samgr-permission-diagnostic"
OUTPUT = ROOT / "work/composer-probe-root/system/bin/samgr-get-sa-probe"
MANIFEST = ROOT / "outputs/reports/H7-SAMGR-GET-SA-PROBE.json"

SOURCE_SHA256 = "63318af1e34116660928b63b3b075b4af5cf375e55376b2221f073b5585398e7"
PATCH = (0x90178, bytes.fromhex("e80f40f9"), "GetSystemAbilityInner after object lookup")
REPLACEMENT = bytes.fromhex("000020d4")


def main() -> None:
    data = bytearray(SOURCE.read_bytes())
    source_hash = hashlib.sha256(data).hexdigest()
    if source_hash != SOURCE_SHA256:
        raise SystemExit(f"unexpected SAMgr diagnostic SHA256: {source_hash}")
    offset, original, label = PATCH
    actual = bytes(data[offset : offset + 4])
    if actual != original:
        raise SystemExit(f"unexpected bytes at 0x{offset:x}: {actual.hex()}")
    data[offset : offset + 4] = REPLACEMENT
    OUTPUT.write_bytes(data)
    MANIFEST.write_text(json.dumps({
        "source_sha256": source_hash,
        "output_sha256": hashlib.sha256(data).hexdigest(),
        "patch": {
            "function": label,
            "va": "0x91178",
            "file_offset": "0x90178",
            "original_bytes": original.hex(),
            "tracer_word": "f9400fe8",
            "replacement": REPLACEMENT.hex(),
        },
        "observation": "sp+0x18 holds the sptr object returned by the lookup virtual call",
    }, indent=2) + "\n", encoding="utf-8")
    print(hashlib.sha256(data).hexdigest())


if __name__ == "__main__":
    main()

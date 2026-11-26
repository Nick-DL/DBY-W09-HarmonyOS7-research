#!/usr/bin/env python3
"""Observe the object lookup result in SAMgr's GetSystemAbility handler."""

from __future__ import annotations

import hashlib
import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "work/composer-probe-root/system/bin/samgr-permission-diagnostic"
OUTPUT = ROOT / "work/composer-probe-root/system/bin/samgr-query-probe"
MANIFEST = ROOT / "outputs/reports/H7-SAMGR-QUERY-PROBE.json"

SOURCE_SHA256 = "63318af1e34116660928b63b3b075b4af5cf375e55376b2221f073b5585398e7"
PATCHES = (
    (0x8EFE4, 0x8DFE4, bytes.fromhex("e81b40f9"),
     "SAMgr CheckSystemAbilityImmeInner after object lookup"),
)
REPLACEMENT = bytes.fromhex("000020d4")


def main() -> None:
    data = bytearray(SOURCE.read_bytes())
    source_hash = hashlib.sha256(data).hexdigest()
    if source_hash != SOURCE_SHA256:
        raise SystemExit(f"unexpected SAMgr diagnostic SHA256: {source_hash}")
    records = []
    for va, file_offset, original, function in PATCHES:
        actual = bytes(data[file_offset : file_offset + 4])
        if actual != original:
            raise SystemExit(
                f"unexpected bytes at 0x{file_offset:x}: {actual.hex()}"
            )
        data[file_offset : file_offset + 4] = REPLACEMENT
        records.append(
            {
                "function": function,
                "va": f"0x{va:x}",
                "file_offset": f"0x{file_offset:x}",
                "original": original.hex(),
                "replacement": REPLACEMENT.hex(),
            }
        )
    OUTPUT.write_bytes(data)
    output_hash = hashlib.sha256(data).hexdigest()
    MANIFEST.write_text(
        json.dumps(
            {
                "source_sha256": source_hash,
                "output_sha256": output_hash,
                "patches": records,
                "observation": "sp+0x18 contains the SAMgr object lookup result",
            },
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    print(output_hash)


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Patch GetSystemAbilityInner at entry+4 to observe whether code-12 requests reach it.

The first instruction is pacibsp, which the tracer cannot single-step (SIGILL), so the
breakpoint is placed on the following prologue instruction.
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "work/composer-probe-root/system/bin/samgr-permission-diagnostic"
OUTPUT = ROOT / "work/composer-probe-root/system/bin/samgr-get-entry-probe"
MANIFEST = ROOT / "outputs/reports/H7-SAMGR-GET-ENTRY-PROBE.json"

SOURCE_SHA256 = "63318af1e34116660928b63b3b075b4af5cf375e55376b2221f073b5585398e7"
PATCH = (0x900bc, bytes.fromhex("ffc301d1"), "SystemAbilityManagerStub::GetSystemAbilityInner entry+4")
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
            "va": "0x910bc",
            "file_offset": "0x900bc",
            "original_bytes": original.hex(),
            "tracer_word": "d101c3ff",
            "replacement": REPLACEMENT.hex(),
            "reason": "pacibsp at 0x910b8 cannot be single-stepped by the tracer (SIGILL)",
            "registers": "x0=this, x1=systemAbilityId (if message-parcel overload), x2=data",
        },
    }, indent=2) + "\n", encoding="utf-8")
    print(hashlib.sha256(data).hexdigest())


if __name__ == "__main__":
    main()

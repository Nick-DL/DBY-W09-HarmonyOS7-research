#!/usr/bin/env python3
"""Patch LoadRemoteSystemAbilityInner at entry+4 to observe code-12 requests.

The first instruction is pacibsp, which this kernel's single-step tracer cannot
execute reliably.  The breakpoint is therefore placed on the following prologue
instruction.  x0=this, x1=data parcel, x2=reply parcel at this point.
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "work/composer-probe-root/system/bin/samgr-permission-diagnostic"
OUTPUT = ROOT / "work/composer-probe-root/system/bin/samgr-loadremote-entry-probe"
MANIFEST = ROOT / "outputs/reports/H7-SAMGR-LOADREMOTE-ENTRY-PROBE.json"

SOURCE_SHA256 = "63318af1e34116660928b63b3b075b4af5cf375e55376b2221f073b5585398e7"
PATCH = (0x8C728, bytes.fromhex("ff4305d1"), "SystemAbilityManagerStub::LoadRemoteSystemAbilityInner entry+4")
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
    MANIFEST.parent.mkdir(parents=True, exist_ok=True)
    MANIFEST.write_text(json.dumps({
        "source_sha256": source_hash,
        "output_sha256": hashlib.sha256(data).hexdigest(),
        "patch": {
            "function": label,
            "va": "0x8d728",
            "file_offset": "0x8c728",
            "original_bytes": original.hex(),
            "tracer_word": "d10543ff",
            "replacement": REPLACEMENT.hex(),
            "reason": "pacibsp at 0x8d724 cannot be single-stepped by the tracer (SIGILL)",
            "registers": "x0=this, x1=data parcel, x2=reply parcel",
        },
    }, indent=2) + "\n", encoding="utf-8")
    print(hashlib.sha256(data).hexdigest())


if __name__ == "__main__":
    main()

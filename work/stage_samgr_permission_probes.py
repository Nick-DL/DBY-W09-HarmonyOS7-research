#!/usr/bin/env python3
"""Stage SAMgr CheckSystemAbilityImmeInner branch probes.

Targets (VA -> file offset = VA - 0x1000):
  0x8ed10  lsr w8, w0, #0x18        ; w0 == requested SA id
  0x8ed30  tbz w0, #0, 0x8ee40      ; w0 == CheckGetSAPermission() result
  0x8ed2c  bl  0x8e748              ; -> NOP the permission-gate branch instead

The first two are ordinary instructions, so a plain brk breakpoint is safe.
The bypass variant keeps CheckGetSAPermission() executing but replaces the
conditional branch with NOP, so a denied check no longer aborts the query.
This is a private-chroot lab patch only; it does not touch the host SAMgr.
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "work/composer-probe-root/system/bin/samgr-permission-diagnostic"
BIN = ROOT / "work/composer-probe-root/system/bin"
MANIFEST = ROOT / "outputs/reports/H7-SAMGR-PERMISSION-PROBES.json"
SOURCE_SHA256 = "63318af1e34116660928b63b3b075b4af5cf375e55376b2221f073b5585398e7"

BRK = bytes.fromhex("000020d4")
NOP = bytes.fromhex("1f2003d5")

BREAKPOINTS = {
    "samgr-said-entry-probe": {
        "file_offset": 0x8DD10,
        "original": bytes.fromhex("087c1853"),  # lsr w8, w0, #0x18
        "stage": "w0 == requested SA id",
    },
    "samgr-permissionbranch-entry-probe": {
        "file_offset": 0x8DD30,
        "original": bytes.fromhex("80080036"),  # tbz w0, #0, 0x8ee40
        "stage": "w0 == CheckGetSAPermission() result",
    },
}

BYPASS = {
    "samgr-permission-nop": {
        "file_offset": 0x8DD30,
        "original": bytes.fromhex("80080036"),
        "replacement": NOP,
        "stage": "permission gate forced open (lab patch)",
    },
}


def main() -> None:
    data = bytearray(SOURCE.read_bytes())
    source_hash = hashlib.sha256(data).hexdigest()
    if source_hash != SOURCE_SHA256:
        raise SystemExit(f"unexpected SAMgr diagnostic SHA256: {source_hash}")

    records = {"source_sha256": source_hash, "outputs": {}}

    for name, spec in BREAKPOINTS.items():
        patched = bytearray(data)
        offset = spec["file_offset"]
        actual = bytes(patched[offset : offset + 4])
        if actual != spec["original"]:
            raise SystemExit(f"unexpected bytes at 0x{offset:x} for {name}: {actual.hex()}")
        patched[offset : offset + 4] = BRK
        out = BIN / name
        out.write_bytes(patched)
        records["outputs"][name] = {
            "output_sha256": hashlib.sha256(patched).hexdigest(),
            "va": f"0x{offset + 0x1000:x}",
            "file_offset": f"0x{offset:x}",
            "stage": spec["stage"],
            "original_bytes": spec["original"].hex(),
            "tracer_word": spec["original"].hex(),
            "replacement": BRK.hex(),
        }
        print(name, records["outputs"][name]["output_sha256"])

    for name, spec in BYPASS.items():
        patched = bytearray(data)
        offset = spec["file_offset"]
        actual = bytes(patched[offset : offset + 4])
        if actual != spec["original"]:
            raise SystemExit(f"unexpected bytes at 0x{offset:x} for {name}: {actual.hex()}")
        patched[offset : offset + 4] = spec["replacement"]
        out = BIN / name
        out.write_bytes(patched)
        records["outputs"][name] = {
            "output_sha256": hashlib.sha256(patched).hexdigest(),
            "va": f"0x{offset + 0x1000:x}",
            "file_offset": f"0x{offset:x}",
            "stage": spec["stage"],
            "original_bytes": spec["original"].hex(),
            "replacement": spec["replacement"].hex(),
        }
        print(name, records["outputs"][name]["output_sha256"])

    MANIFEST.write_text(json.dumps(records, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()

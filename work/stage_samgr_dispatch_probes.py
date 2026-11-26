#!/usr/bin/env python3
"""Stage two SAMgr dispatch probes after interface-token validation.

The probes distinguish:
  tokenAccepted  VA 0x968a4  descriptor matched; handler map lookup begins
  handlerFound   VA 0x969d8  a handler node matched the transaction code

Both are ordinary instructions (not pacibsp), so a plain brk breakpoint is safe.
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "work/composer-probe-root/system/bin/samgr-permission-diagnostic"
BIN = ROOT / "work/composer-probe-root/system/bin"
MANIFEST = ROOT / "outputs/reports/H7-SAMGR-DISPATCH-PROBES.json"
SOURCE_SHA256 = "63318af1e34116660928b63b3b075b4af5cf375e55376b2221f073b5585398e7"
PATCHES = {
    "samgr-tokenaccept-entry-probe": (0x958A4, "e00316aa", "token accepted", "x21=request code"),
    "samgr-handlerhit-entry-probe": (0x959D8, "351540f9", "handler lookup hit", "x21=handler, x9=map node"),
}
REPLACEMENT = bytes.fromhex("000020d4")


def main() -> None:
    source = bytearray(SOURCE.read_bytes())
    source_hash = hashlib.sha256(source).hexdigest()
    if source_hash != SOURCE_SHA256:
        raise SystemExit(f"unexpected SAMgr diagnostic SHA256: {source_hash}")
    records = {"source_sha256": source_hash, "outputs": {}}
    for name, (offset, original_hex, stage, registers) in PATCHES.items():
        data = bytearray(source)
        actual = bytes(data[offset : offset + 4])
        if actual != bytes.fromhex(original_hex):
            raise SystemExit(f"unexpected bytes at 0x{offset:x} for {name}: {actual.hex()}")
        data[offset : offset + 4] = REPLACEMENT
        out = BIN / name
        out.write_bytes(data)
        records["outputs"][name] = {
            "output_sha256": hashlib.sha256(data).hexdigest(),
            "va": f"0x{offset + 0x1000:x}",
            "file_offset": f"0x{offset:x}",
            "stage": stage,
            "original_bytes": original_hex,
            "tracer_word": bytes.fromhex(original_hex)[::-1].hex(),
            "replacement": REPLACEMENT.hex(),
            "registers": registers,
        }
        print(name, records["outputs"][name]["output_sha256"])
    MANIFEST.write_text(json.dumps(records, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Break inside SystemAbilityManagerProxy::GetSystemAbility(int)."""

from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "work/composer-probe-root/lib64/libsamgr_proxy.z.so"
MODE = (
    "generic"
    if "--generic" in sys.argv
    else ("remote" if "--remote" in sys.argv else ("cache" if "--cache" in sys.argv else "ondemand"))
)
OUTPUT = ROOT / f"work/composer-probe-root/lib64/samgr-proxy-{MODE}-probe.z.so"
MANIFEST = ROOT / f"outputs/reports/H7-SAMGR-PROXY-{MODE.upper()}-PROBE.json"

SOURCE_SHA256 = "fff273dc78867f6eb63200b4110802bc93037eba8b83aaac45af64296af08725"
if MODE == "ondemand":
    VA, FILE_OFFSET = 0x20C74, 0x1FC74
    ORIGINAL = bytes.fromhex("c0020036")
    FUNCTION = "non-virtual SystemAbilityManagerProxy::GetSystemAbility after IsOnDemandSystemAbility"
    REPLACEMENT = bytes.fromhex("000020d4")
elif MODE == "generic":
    VA, FILE_OFFSET = 0x20C74, 0x1FC74
    ORIGINAL = bytes.fromhex("c0020036")
    FUNCTION = "non-virtual SystemAbilityManagerProxy::GetSystemAbility forced observed false branch"
    REPLACEMENT = bytes.fromhex("16000014")  # b +0x58 to the normal GetSystemAbilityWrapper path
elif MODE == "cache":
    VA, FILE_OFFSET = 0x2E67C, 0x2D67C
    ORIGINAL = bytes.fromhex("e8234039")
    FUNCTION = "SystemAbilityManagerProxy::GetSystemAbility after local-cache lookup"
else:
    VA, FILE_OFFSET = 0x2E7B4, 0x2D7B4
    ORIGINAL = bytes.fromhex("e80340f9")
    FUNCTION = "SystemAbilityManagerProxy::GetSystemAbility after remote lookup"
if MODE not in ("ondemand", "generic"):
    REPLACEMENT = bytes.fromhex("000020d4")


def main() -> None:
    data = bytearray(SOURCE.read_bytes())
    source_hash = hashlib.sha256(data).hexdigest()
    if source_hash != SOURCE_SHA256:
        raise SystemExit(f"unexpected samgr proxy SHA256: {source_hash}")
    actual = bytes(data[FILE_OFFSET : FILE_OFFSET + 4])
    if actual != ORIGINAL:
        raise SystemExit(f"unexpected bytes at 0x{FILE_OFFSET:x}: {actual.hex()}")
    data[FILE_OFFSET : FILE_OFFSET + 4] = REPLACEMENT
    OUTPUT.write_bytes(data)
    output_hash = hashlib.sha256(data).hexdigest()
    MANIFEST.write_text(
        json.dumps(
            {
                "source_sha256": source_hash,
                "output_sha256": output_hash,
                "mode": MODE,
                "function": FUNCTION,
                "va": f"0x{VA:x}",
                "file_offset": f"0x{FILE_OFFSET:x}",
                "original": ORIGINAL.hex(),
                "replacement": REPLACEMENT.hex(),
            },
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    print(output_hash)


if __name__ == "__main__":
    main()

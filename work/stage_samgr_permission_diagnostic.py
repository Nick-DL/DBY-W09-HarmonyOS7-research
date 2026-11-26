#!/usr/bin/env python3
"""Create a reviewed SAMgr copy that bypasses native-token checks.

This is a laboratory-only copy. It exists so the DBY isolation environment can
exercise the real WKI RenderService and composer stack without the unavailable
H7 native-token setup. The original donor binary and device system partition
are never modified.
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "work/userspace-audit/elf/system/bin/samgr"
OUTPUT = ROOT / "work/composer-probe-root/system/bin/samgr-permission-diagnostic"
MANIFEST = ROOT / "outputs/reports/H7-SAMGR-PERMISSION-DIAGNOSTIC-MANIFEST.json"

SOURCE_SHA256 = "7474a2bfa07e99e19ee5ce5f0192c5465111db7bb19f6edec3aac3a999dd1b2c"
PATCHES = (
    # VA 0x905f4: reject unless AccessToken type is 1. Unknown token type is
    # the expected state before H7 init installs the native token database.
    (0x8F5F4, bytes.fromhex("81080054"), bytes.fromhex("1f2003d5")),
    # VA 0x90620: second SELinux/native-permission gate on AddSystemAbility.
    # Bypass only the result branch; the service object is still parsed and
    # inserted through SAMgr's normal implementation.
    (0x8F620, bytes.fromhex("60110036"), bytes.fromhex("1f2003d5")),
    # VA 0x90df8 and 0x9111c: the normal and immediate
    # CheckSystemAbility request handlers consult the same unavailable
    # native-token permission source before returning the registered object.
    # Keep object existence and serialization checks intact.
    (0x8FDF8, bytes.fromhex("c00e0036"), bytes.fromhex("1f2003d5")),
    (0x9011C, bytes.fromhex("c00e0036"), bytes.fromhex("1f2003d5")),
    # VA 0x90e04 and 0x91128: the actual
    # GetSystemAbilityInner/CheckSystemAbilityInner permission result checks.
    # The public SAMgr source places the object lookup immediately after this
    # check. Keep the lookup and reply serialization unchanged.
    (0x8FE04, bytes.fromhex("60070036"), bytes.fromhex("1f2003d5")),
    (0x90128, bytes.fromhex("60070036"), bytes.fromhex("1f2003d5")),
)


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def main() -> None:
    source = SOURCE.read_bytes()
    source_hash = sha256(source)
    if source_hash != SOURCE_SHA256:
        raise SystemExit(
            f"unexpected SAMgr SHA256: {source_hash}; expected {SOURCE_SHA256}"
        )

    patched = bytearray(source)
    records = []
    for offset, expected, replacement in PATCHES:
        actual = bytes(patched[offset : offset + len(expected)])
        if actual != expected:
            raise SystemExit(
                f"unexpected bytes at file offset 0x{offset:x}: "
                f"{actual.hex()} != {expected.hex()}"
            )
        patched[offset : offset + len(replacement)] = replacement
        records.append(
            {
                "file_offset": f"0x{offset:x}",
                "original": expected.hex(),
                "replacement": replacement.hex(),
            }
        )

    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_bytes(patched)
    MANIFEST.parent.mkdir(parents=True, exist_ok=True)
    MANIFEST.write_text(
        json.dumps(
            {
                "kind": "laboratory-only SAMgr permission diagnostic",
                "source": str(SOURCE),
                "source_sha256": source_hash,
                "output": str(OUTPUT),
                "output_sha256": sha256(patched),
                "patches": records,
                "scope": (
                    "Bypasses the two unknown-native-token gates before the "
                    "normal SAMgr AddSystemAbility implementation. Does not "
                    "modify host files or device partitions."
                ),
            },
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    print(f"source={source_hash}")
    print(f"output={sha256(patched)}")
    print(OUTPUT)


if __name__ == "__main__":
    main()

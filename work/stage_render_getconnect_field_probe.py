#!/usr/bin/env python3
"""Break at RSSingleRenderProcessManager::GetConnectToRenderConnection.

The tracer reports both x0 and the sptr stored at x0 + 0x30.  The breakpoint
replaces the first instruction, so it must only be used by composer_syscalls,
which restores the original instruction before single-stepping.
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "work/composer-probe-root/lib64/local-librender_service.z.so"
OUTPUT = ROOT / "work/composer-probe-root/lib64/getconnect-field-librender_service.z.so"
MANIFEST = ROOT / "outputs/reports/H7-RENDER-GETCONNECT-FIELD-PROBE.json"

SOURCE_SHA256 = "cc5403507ea7fb71a32cbc133b3e4c7395b98e2237f6265bf08834aa6904c19d"
VA = 0x5B91A8
FILE_OFFSET = 0x5B81A8
ORIGINAL = bytes.fromhex("091840f9")  # ldr x9, [x0, #0x30]
FUNCTION = "OHOS::Rosen::RSSingleRenderProcessManager::GetConnectToRenderConnection"
REPLACEMENT = bytes.fromhex("000020d4")  # brk #0


def main() -> None:
    data = bytearray(SOURCE.read_bytes())
    source_hash = hashlib.sha256(data).hexdigest()
    if source_hash != SOURCE_SHA256:
        raise SystemExit(f"unexpected RenderService SHA256: {source_hash}")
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
                "function": FUNCTION,
                "va": f"0x{VA:x}",
                "file_offset": f"0x{FILE_OFFSET:x}",
                "original": ORIGINAL.hex(),
                "replacement": REPLACEMENT.hex(),
                "trace_field": "x0 + 0x30",
            },
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    print(output_hash)


if __name__ == "__main__":
    main()

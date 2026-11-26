#!/usr/bin/env python3
"""Make H7 hilog report every level inside the lab (verbose logging).

lab chroot 里默认只放行 >= INFO 的日志，BootAnimation 的 LOGD（读 zip、每帧
文件名）全部被丢弃，导致“画面没出来”无法定位。这个补丁把
HiLogIsLoggableInner 的实体改成 `mov w0,#1; ret`，让 LOGD 也进
hilog sink，只作用于私有实验室副本。
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "work/composer-probe-root/lib64/libhilog_inner.so"
OUTPUT = ROOT / "work/composer-probe-root/lib64/libhilog_inner-verbose.so"
MANIFEST = ROOT / "outputs/reports/H7-HILOG-VERBOSE-PATCH.json"

VA = 0x16E0C          # real HiLogIsLoggableInner body (0x42428 is a tail branch)
FILE_OFFSET = VA - 0x1000
REPLACEMENT = bytes.fromhex("20008052c0035fd6")  # mov w0,#1 ; ret


def main() -> None:
    data = bytearray(SOURCE.read_bytes())
    original = bytes(data[FILE_OFFSET : FILE_OFFSET + 4])
    if original[:2] == b"\x00\x00":
        raise SystemExit(f"unexpected bytes at 0x{FILE_OFFSET:x}: {original.hex()}")
    data[FILE_OFFSET : FILE_OFFSET + len(REPLACEMENT)] = REPLACEMENT
    OUTPUT.write_bytes(data)
    record = {
        "source": str(SOURCE.relative_to(ROOT)).replace("\\", "/"),
        "source_sha256": hashlib.sha256(SOURCE.read_bytes()).hexdigest(),
        "output": str(OUTPUT.relative_to(ROOT)).replace("\\", "/"),
        "output_sha256": hashlib.sha256(data).hexdigest(),
        "function": "OHOS::HiviewDFX::HiLogIsLoggableInner(unsigned int, char const*, LogLevel)",
        "va": f"0x{VA:x}",
        "file_offset": f"0x{FILE_OFFSET:x}",
        "original_bytes": original.hex(),
        "replacement_bytes": REPLACEMENT.hex(),
        "effect": "all hilog levels (incl. LOGD) are accepted in the lab",
        "scope": "private lab copy only",
    }
    MANIFEST.write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")
    print(record["output_sha256"])


if __name__ == "__main__":
    main()
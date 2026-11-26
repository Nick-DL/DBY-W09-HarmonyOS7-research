#!/usr/bin/env python3
"""Force the H7 RenderService interface-code access verifier to allow calls.

Target (librender_service_base.z.so):
  _ZNK4OHOS5Rosen33RSInterfaceCodeAccessVerifierBase25IsInterfaceCodeAccessibleEj
  VA 0x4e02f0, file offset 0x4df2f0 (text LOAD is VA-0x1000)
  entry: d503237f  pacibsp

Every RenderService stub (RSRenderServiceStub, RSClientToRenderConnectionStub,
RSClientToServiceConnectionStub) asks this verifier before dispatching an IPC
code. In the lab the caller is an ordinary host process with a synthetic access
token, so the verifier denies every code and the stub answers with a bare
4-byte error reply.

This patch replaces the function entry with
    mov w0, #1
    ret
so the check always passes inside the private chroot lab only. It does not
touch the device's real render_service installation or any host policy.
"""

from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "work/composer-probe-root/lib64/librender_service_base.z.so"
OUTPUT = ROOT / "work/composer-probe-root/lib64/librender_service_base-allow.z.so"
MANIFEST = ROOT / "outputs/reports/H7-RS-ACCESS-VERIFIER-PATCH.json"

VA = 0x4E02F0
FILE_OFFSET = VA - 0x1000
ORIGINAL = bytes.fromhex("7f2303d5")  # pacibsp
ALLOW = bytes.fromhex("20008052c0035fd6")  # mov w0,#1 ; ret

FUNCTION = (
    "OHOS::Rosen::RSInterfaceCodeAccessVerifierBase::IsInterfaceCodeAccessible(unsigned int)"
)


def main() -> None:
    data = bytearray(SOURCE.read_bytes())
    actual = bytes(data[FILE_OFFSET : FILE_OFFSET + 4])
    if actual != ORIGINAL:
        raise SystemExit(f"unexpected bytes at 0x{FILE_OFFSET:x}: {actual.hex()}")
    if len(data) < FILE_OFFSET + len(ALLOW):
        raise SystemExit("unexpected truncated library")
    data[FILE_OFFSET : FILE_OFFSET + len(ALLOW)] = ALLOW
    OUTPUT.write_bytes(data)
    record = {
        "source": str(SOURCE.relative_to(ROOT)).replace("\\", "/"),
        "source_sha256": hashlib.sha256(SOURCE.read_bytes()).hexdigest(),
        "output": str(OUTPUT.relative_to(ROOT)).replace("\\", "/"),
        "output_sha256": hashlib.sha256(data).hexdigest(),
        "function": FUNCTION,
        "va": f"0x{VA:x}",
        "file_offset": f"0x{FILE_OFFSET:x}",
        "original_bytes": ORIGINAL.hex(),
        "replacement_bytes": ALLOW.hex(),
        "scope": "private chroot lab only; device installation untouched",
    }
    MANIFEST.write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")
    print(record["output_sha256"])


if __name__ == "__main__":
    sys.exit(main())
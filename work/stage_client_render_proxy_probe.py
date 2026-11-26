#!/usr/bin/env python3
"""Break after RSRenderServiceClient resolves its render-service proxy."""

from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "work/composer-probe-root/lib64/librender_service_base.z.so"
CONNECT = "--connect" in sys.argv
SAMGR = "--samgr" in sys.argv
VTARGET = "--vtarget" in sys.argv
OUTPUT = ROOT / (
    "work/composer-probe-root/lib64/client-vtarget-probe-librender_service_base.z.so"
    if VTARGET
    else (
        "work/composer-probe-root/lib64/client-samgr-sa10-probe-librender_service_base.z.so"
        if SAMGR
        else (
            "work/composer-probe-root/lib64/client-connect-proxy-librender_service_base.z.so"
            if CONNECT
            else "work/composer-probe-root/lib64/client-proxy-probe-librender_service_base.z.so"
        )
    )
)
MANIFEST = ROOT / (
    "outputs/reports/H7-CLIENT-VTABLE-TARGET-PROBE.json"
    if VTARGET
    else (
        "outputs/reports/H7-CLIENT-SAMGR-SA10-PROBE.json"
        if SAMGR
        else (
            "outputs/reports/H7-CLIENT-CONNECT-PROXY-PROBE.json"
            if CONNECT
            else "outputs/reports/H7-CLIENT-RENDER-PROXY-PROBE.json"
        )
    )
)

SOURCE_SHA256 = "0a699e2317dab4699117a90e7e21d5727bd823e3474a70ebaed4d32667e519ff"
if VTARGET:
    VA = 0x87478C
    FILE_OFFSET = 0x87378C
    ORIGINAL = bytes.fromhex("e8830091")  # add x8, sp, #0x20
    FUNCTION = "RSRenderServiceConnectHub::Connect before GetSystemAbility indirect call"
    OBSERVATION = "x9 contains the actual vtable[+0x20] target"
elif SAMGR:
    VA = 0x874794
    FILE_OFFSET = 0x873794
    ORIGINAL = bytes.fromhex("e01340f9")  # ldr x0, [sp, #0x20]
    FUNCTION = "OHOS::Rosen::RSRenderServiceConnectHub::Connect after GetSystemAbility"
    OBSERVATION = "sp+0x20 / sp+0x28 contain the SA10 sptr pair"
elif CONNECT:
    VA = 0x8747A8
    FILE_OFFSET = 0x8737A8
    ORIGINAL = bytes.fromhex("60020037")  # tbnz w0, #0, ...
    FUNCTION = "OHOS::Rosen::RSRenderServiceConnectHub::Connect after IsProxyObject"
    OBSERVATION = "w0 contains IsProxyObject() result"
else:
    VA = 0x85ED14
    FILE_OFFSET = 0x85DD14
    ORIGINAL = bytes.fromhex("f32341a9")  # ldp x19, x8, [sp, #0x10]
    FUNCTION = "OHOS::Rosen::RSRenderServiceClient::GetDefaultScreenId"
    OBSERVATION = "GetRenderService() return pair before ldp reads it"
REPLACEMENT = bytes.fromhex("000020d4")


def main() -> None:
    data = bytearray(SOURCE.read_bytes())
    source_hash = hashlib.sha256(data).hexdigest()
    if source_hash != SOURCE_SHA256:
        raise SystemExit(f"unexpected RenderService base SHA256: {source_hash}")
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
                "observation": OBSERVATION,
            },
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    print(output_hash)


if __name__ == "__main__":
    main()

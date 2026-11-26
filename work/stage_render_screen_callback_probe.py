#!/usr/bin/env python3
"""Add an isolated breakpoint at HdiBackend::OnScreenHotplug."""

from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "work/composer-probe-root/lib64/local-librender_service.z.so"
PROCESS = "--process" in sys.argv
HWCDEAD = "--hwcdead" in sys.argv
DISCONNECT = "--disconnect" in sys.argv
DEFAULT = "--default" in sys.argv
AGENT = "--agent" in sys.argv
OUTPUT = ROOT / (
    "work/composer-probe-root/lib64/process-screen-connected-librender_service.z.so"
    if PROCESS
    else (
        "work/composer-probe-root/lib64/agent-default-screen-librender_service.z.so"
        if AGENT
        else (
            "work/composer-probe-root/lib64/default-screen-librender_service.z.so"
            if DEFAULT
            else (
                "work/composer-probe-root/lib64/disconnect-screen-librender_service.z.so"
                if DISCONNECT
                else (
                    "work/composer-probe-root/lib64/hwc-dead-librender_service.z.so"
                    if HWCDEAD
                    else "work/composer-probe-root/lib64/screen-callback-librender_service.z.so"
                )
            )
        )
    )
)
MANIFEST = ROOT / (
    "outputs/reports/H7-RENDER-PROCESS-SCREEN-PROBE.json"
    if PROCESS
    else (
        "outputs/reports/H7-RENDER-AGENT-DEFAULT-SCREEN-PROBE.json"
        if AGENT
        else (
            "outputs/reports/H7-RENDER-DEFAULT-SCREEN-PROBE.json"
            if DEFAULT
            else (
                "outputs/reports/H7-RENDER-DISCONNECT-SCREEN-PROBE.json"
                if DISCONNECT
                else (
                    "outputs/reports/H7-RENDER-HWC-DEAD-PROBE.json"
                    if HWCDEAD
                    else "outputs/reports/H7-RENDER-SCREEN-CALLBACK-PROBE.json"
                )
            )
        )
    )
)

SOURCE_SHA256 = "cc5403507ea7fb71a32cbc133b3e4c7395b98e2237f6265bf08834aa6904c19d"
if PROCESS:
    FILE_OFFSET = 0x5E30C8
    ORIGINAL = bytes.fromhex("ff8303d1")
    FUNCTION = "OHOS::Rosen::RSScreenManager::ProcessScreenConnected"
elif HWCDEAD:
    FILE_OFFSET = 0x5E28C0
    ORIGINAL = bytes.fromhex("ffc301d1")
    FUNCTION = "OHOS::Rosen::RSScreenManager::OnHwcDeadEvent"
elif DISCONNECT:
    FILE_OFFSET = 0x5E3E5C
    ORIGINAL = bytes.fromhex("ff8301d1")
    FUNCTION = "OHOS::Rosen::RSScreenManager::ProcessScreenDisConnected"
elif DEFAULT:
    FILE_OFFSET = 0x5E5FB8
    ORIGINAL = bytes.fromhex("08600191")
    FUNCTION = "OHOS::Rosen::RSScreenManager::GetDefaultScreenId"
elif AGENT:
    FILE_OFFSET = 0x5D0118
    ORIGINAL = bytes.fromhex("480100b4")
    FUNCTION = "OHOS::Rosen::RSScreenManagerAgent::GetDefaultScreenId"
else:
    FILE_OFFSET = 0x6F617C
    ORIGINAL = bytes.fromhex("ff4301d1")
    FUNCTION = "OHOS::Rosen::HdiBackend::OnScreenHotplug"
REPLACEMENT = bytes.fromhex("000020d4")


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
                "file_offset": f"0x{FILE_OFFSET:x}",
                "function": FUNCTION,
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

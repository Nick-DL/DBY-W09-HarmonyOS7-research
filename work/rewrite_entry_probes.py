from pathlib import Path

remote = '''#!/usr/bin/env python3
"""Patch SystemAbilityManagerStub::OnRemoteRequest at entry+4 to observe request codes.

The first instruction is pacibsp. Single-stepping pacibsp under this kernel raises
SIGILL, so the breakpoint is placed on the following prologue instruction instead.
x1 still holds the incoming request code at that point.
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "work/composer-probe-root/system/bin/samgr-permission-diagnostic"
OUTPUT = ROOT / "work/composer-probe-root/system/bin/samgr-remote-entry-probe"
MANIFEST = ROOT / "outputs/reports/H7-SAMGR-REMOTE-ENTRY-PROBE.json"

SOURCE_SHA256 = "63318af1e34116660928b63b3b075b4af5cf375e55376b2221f073b5585398e7"
PATCH = (0x95758, bytes.fromhex("ff0302d1"), "SystemAbilityManagerStub::OnRemoteRequest entry+4")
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
    MANIFEST.write_text(json.dumps({
        "source_sha256": source_hash,
        "output_sha256": hashlib.sha256(data).hexdigest(),
        "patch": {
            "function": label,
            "va": "0x96758",
            "file_offset": "0x95758",
            "original_bytes": original.hex(),
            "tracer_word": "d10203ff",
            "replacement": REPLACEMENT.hex(),
            "reason": "pacibsp at 0x96754 cannot be single-stepped by the tracer (SIGILL)",
            "registers": "x1=request code, x2=data parcel, x3=reply parcel, x4=option",
        },
    }, indent=2) + "\\n", encoding="utf-8")
    print(hashlib.sha256(data).hexdigest())


if __name__ == "__main__":
    main()
'''
Path('work/stage_samgr_remote_entry_probe.py').write_text(remote, encoding='utf-8', newline='\n')

getentry = '''#!/usr/bin/env python3
"""Patch GetSystemAbilityInner at entry+4 to observe whether code-12 requests reach it.

The first instruction is pacibsp, which the tracer cannot single-step (SIGILL), so the
breakpoint is placed on the following prologue instruction.
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "work/composer-probe-root/system/bin/samgr-permission-diagnostic"
OUTPUT = ROOT / "work/composer-probe-root/system/bin/samgr-get-entry-probe"
MANIFEST = ROOT / "outputs/reports/H7-SAMGR-GET-ENTRY-PROBE.json"

SOURCE_SHA256 = "63318af1e34116660928b63b3b075b4af5cf375e55376b2221f073b5585398e7"
PATCH = (0x900bc, bytes.fromhex("ffc301d1"), "SystemAbilityManagerStub::GetSystemAbilityInner entry+4")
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
    MANIFEST.write_text(json.dumps({
        "source_sha256": source_hash,
        "output_sha256": hashlib.sha256(data).hexdigest(),
        "patch": {
            "function": label,
            "va": "0x910bc",
            "file_offset": "0x900bc",
            "original_bytes": original.hex(),
            "tracer_word": "d101c3ff",
            "replacement": REPLACEMENT.hex(),
            "reason": "pacibsp at 0x910b8 cannot be single-stepped by the tracer (SIGILL)",
            "registers": "x0=this, x1=systemAbilityId (if message-parcel overload), x2=data",
        },
    }, indent=2) + "\\n", encoding="utf-8")
    print(hashlib.sha256(data).hexdigest())


if __name__ == "__main__":
    main()
'''
Path('work/stage_samgr_get_entry_probe.py').write_text(getentry, encoding='utf-8', newline='\n')
print('written')

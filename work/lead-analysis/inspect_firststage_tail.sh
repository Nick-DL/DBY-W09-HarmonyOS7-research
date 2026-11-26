#!/bin/bash
# Inspect the tail of the firststage log after the NUL hole; report device reboot reason.
set -u
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-c2/device-firststage.log
python3 - "$F" <<'PY'
import sys, pathlib
b = pathlib.Path(sys.argv[1]).read_bytes()
print("size", len(b))
i = b.find(b"S32:")
print("S32 at", i)
if i >= 0:
    tail = b[i:]
    print("tail len", len(tail))
    print("tail repr:", repr(tail[:600]))
# any other readable runs after offset 300
import re
seg = b[300:]
for m in re.finditer(rb"[\x20-\x7e\n\t]{6,}", seg):
    print(f"@{300+m.start()}: {m.group()[:300]!r}")
PY

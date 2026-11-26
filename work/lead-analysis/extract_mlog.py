#!/usr/bin/env python3
"""Extract the newest mlog block from a misc region dump."""
import pathlib, re, sys
p = pathlib.Path(sys.argv[1])
b = p.read_bytes()
i = b.rfind(b"h7-direct-secondstage start")
print("marker at", i)
seg = b[i:i+4000] if i >= 0 else b[:2000]
for m in re.finditer(rb"[ -~]{2,300}", seg):
    print(m.group().decode())

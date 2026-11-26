#!/usr/bin/env python3
"""Inspect the misc ring dump: non-zero distribution and readable runs."""
import sys, pathlib, re
p = pathlib.Path(sys.argv[1])
b = p.read_bytes()
print("size", len(b), "nonzero", sum(1 for x in b if x != 0))
# find readable runs
runs = [(m.start(), m.group()) for m in re.finditer(rb"[\x20-\x7e\n\r\t]{8,}", b)]
print("readable runs:", len(runs))
for off, g in runs[:60]:
    print(f"@{off}: {g[:200]!r}")
# also dump first 64 bytes
print("head:", b[:64].hex())

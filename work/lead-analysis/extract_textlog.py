#!/usr/bin/env python3
"""Extract readable text from a log file possibly containing NUL holes / binary."""
import sys, pathlib, re
p = pathlib.Path(sys.argv[1])
if not p.exists():
    print("missing", p); sys.exit(1)
b = p.read_bytes()
print(f"file={p} size={len(b)}")
# show distribution of byte values
nul = b.count(0)
print(f"NUL bytes={nul} ({100.0*nul/max(1,len(b)):.1f}%)")
# strip NULs -> text
t = b.replace(b"\x00", b"\n")
try:
    s = t.decode('utf-8', 'replace')
except Exception:
    s = t.decode('latin-1')
lines = [ln for ln in s.split("\n") if ln.strip()]
print(f"non-empty lines={len(lines)}")
print("=" * 60)
for ln in lines[:400]:
    print(ln[:300])

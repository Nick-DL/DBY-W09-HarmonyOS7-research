#!/bin/bash
# Full listing of the WKI-W10 (HarmonyOS 7) donor ramdisk cpio.
# Container: "HARMONY!" + 2048-byte header, gzip payload (gzip magic located by scan).
set -u
W=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/w10-ramdisk-list.txt
python3 - "$W/ramdisk.img" "$OUT" <<'PY'
import sys, pathlib, gzip, zlib
raw = pathlib.Path(sys.argv[1]).read_bytes()
off = raw.find(b"\x1f\x8b\x08")
print("container magic:", raw[:8], "gzip offset:", off)
_zc = zlib.decompressobj(16 + zlib.MAX_WBITS); d = _zc.decompress(raw[off:])
lines = []
pos = 0; n = 0; total = 0
while pos + 110 <= len(d):
    if d[pos:pos+6] not in (b"070701", b"070702"):
        break
    f = [int(d[pos+6+k*8:pos+14+k*8], 16) for k in range(13)]
    mode, size, nsz = f[1], f[6], f[11]
    nm = d[pos+110:pos+110+nsz-1].decode('utf-8', 'replace')
    doff = (pos+110+nsz+3)//4*4
    body = d[doff:doff+size]
    pos = (doff+size+3)//4*4
    if nm == "TRAILER!!!":
        break
    typ = {0o100000: 'FILE', 0o040000: 'DIR', 0o120000: 'LNK'}.get(mode & 0o170000, oct(mode & 0o170000))
    extra = ''
    if typ == 'LNK':
        extra = ' -> ' + body.decode('utf-8', 'replace')
    lines.append(f"{typ} {size:>9} {mode & 0o7777:04o} {nm}{extra}")
    total += size
    n += 1
pathlib.Path(sys.argv[2]).write_text('\n'.join(lines) + '\n')
print(f"entries={n} total_file_bytes={total} decompressed={len(d)}")
PY
echo "=== init / fstab / bind / early ==="
grep -E 'init|fstab|early|^LNK' "$OUT" | head -60
echo "=== top level (no slash after first component) ==="
grep -E '^[A-Z]+ +[0-9]+ [0-7]+ [^/]+' "$OUT" | head -50
echo "=== saved: $OUT ==="

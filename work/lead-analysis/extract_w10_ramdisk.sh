#!/bin/bash
# Extract the WKI-W10 donor ramdisk cpio and analyse H7 first-stage init.
set -u
W=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
O=/var/tmp/w10rd
rm -rf "$O"; mkdir -p "$O"
python3 - "$W/ramdisk.img" "$O" <<'PY'
import sys, pathlib, zlib, os
raw = pathlib.Path(sys.argv[1]).read_bytes()
out = pathlib.Path(sys.argv[2])
off = raw.find(bytes([0x1f, 0x8b, 0x08]))
d = zlib.decompressobj(16 + zlib.MAX_WBITS).decompress(raw[off:])
pos = 0
n = 0
while pos + 110 <= len(d):
    if d[pos:pos+6] not in (b"070701", b"070702"):
        break
    f = [int(d[pos+6+k*8:pos+14+k*8], 16) for k in range(13)]
    mode, size, nsz = f[1], f[6], f[11]
    name = d[pos+110:pos+110+nsz-1].decode('utf-8', 'replace')
    doff = (pos+110+nsz+3)//4*4
    body = d[doff:doff+size]
    pos = (doff+size+3)//4*4
    if name == "TRAILER!!!":
        break
    rel = name.lstrip("./")
    if not rel or rel == ".":
        n += 1
        continue
    target = out / rel
    typ = mode & 0o170000
    if typ == 0o040000:
        target.mkdir(parents=True, exist_ok=True)
    elif typ == 0o120000:
        target.parent.mkdir(parents=True, exist_ok=True)
        if target.exists() or target.is_symlink():
            target.unlink()
        os.symlink(body.decode(), target)
    elif typ == 0o100000:
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(body)
        os.chmod(target, mode & 0o7777)
    n += 1
print("extracted entries:", n)
PY
echo "=== extracted tree top ==="
ls -la "$O" | head -30
echo "=== bin/init_early strings: fstab / mount / stage ==="
strings -a "$O/bin/init_early" | grep -iE 'fstab|init_early|second_stage|/usr|/vendor|chip_prod|sys_prod|/metadata|/log|mount|selinux|binder' | head -80

#!/bin/bash
# Build C2: HarmonyOS 7 first-stage test initrd for DBY-W09.
#
# Base = donor WKI-W10 ramdisk (HARMONY! container, gzip cpio, /init -> bin/init_early).
# We replace bin/init_early with our static preinit (h7_preinit), keep the real
# init_early as bin/init_early.orig, and repack into a recovery_ramdisk image so
# the test runs in recovery mode (normal boot untouched).
set -eu
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
BI="$ROOT/work/boot-image"
OUT="$ROOT/outputs/candidate-h7-c2"
STOCKRD=/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/recovery_ramdisk.img
SRC=/var/tmp/w10rd
TREE="$OUT/initramfs"
rm -rf "$OUT"; mkdir -p "$TREE"

CFLAGS="-target aarch64-linux-gnu -nostdlib -static -O2 -fno-stack-protector -fno-builtin -fuse-ld=lld -Wl,-e,_start"
echo "== build h7_preinit =="
clang $CFLAGS -o "$BI/h7/h7_preinit" "$BI/h7/h7_preinit.c"
ls -l "$BI/h7/h7_preinit"
sha256sum "$BI/h7/h7_preinit" "$SRC/bin/init_early" | tee "$OUT/source-hashes.txt"

echo "== assemble initramfs tree =="
cp -a "$SRC/." "$TREE/"
mv "$TREE/bin/init_early" "$TREE/bin/init_early.orig"
cp "$BI/h7/h7_preinit" "$TREE/bin/init_early"
chmod 755 "$TREE/bin/init_early" "$TREE/bin/init_early.orig"
ls -l "$TREE/bin/init_early" "$TREE/bin/init_early.orig" "$TREE/init"

echo "== pack cpio + gzip =="
python3 "$BI/pack_initrd.py" "$TREE" /var/tmp/h7-c2.cpio
gzip -9 -n -c /var/tmp/h7-c2.cpio > /var/tmp/h7-c2.cpio.gz
ls -l /var/tmp/h7-c2.cpio /var/tmp/h7-c2.cpio.gz

echo "== wrap into recovery_ramdisk image =="
python3 - "$STOCKRD" /var/tmp/h7-c2.cpio.gz "$OUT/recovery_ramdisk-h7-c2.img" 37748736 <<'PY'
import sys, pathlib, struct, hashlib, gzip
stock = pathlib.Path(sys.argv[1]).read_bytes()
gz = pathlib.Path(sys.argv[2]).read_bytes()
outp = pathlib.Path(sys.argv[3]); part = int(sys.argv[4])
assert stock[:8] == b'ANDROID!'
fields = list(struct.unpack_from('<10I', stock, 8))
page = fields[7]
hdr = bytearray(stock[:page])
struct.pack_into('<I', hdr, 16, len(gz))
img = bytes(hdr) + gz
if len(img) > part: raise SystemExit(f'image {len(img)} > partition {part}')
img += b'\0' * (part - len(img))
outp.write_bytes(img)
# verify
d = gzip.decompress(img[page:page+len(gz)])
assert d[:6] == b'070701'
print(f'page={page} gz={len(gz)} cpio={len(d)} image={len(img)}')
print('sha256', hashlib.sha256(img).hexdigest())
pathlib.Path(str(outp) + '.gz').write_bytes(gz)
PY
sha256sum "$OUT/recovery_ramdisk-h7-c2.img" | tee -a "$OUT/source-hashes.txt"

echo "== validate cpio contents =="
python3 - "$OUT/recovery_ramdisk-h7-c2.img" <<'PY'
import sys, pathlib, struct, gzip, hashlib
b = pathlib.Path(sys.argv[1]).read_bytes()
fields = struct.unpack_from('<10I', b, 8)
page, rsize = fields[7], fields[2]
d = gzip.decompress(b[page:page+rsize])
pos = 0; n = 0; found = {}
while pos + 110 <= len(d) and d[pos:pos+6] in (b'070701', b'070702'):
    f = [int(d[pos+6+k*8:pos+14+k*8], 16) for k in range(13)]
    nm = d[pos+110:pos+110+f[11]-1].decode('utf-8','replace'); doff = (pos+110+f[11]+3)//4*4
    body = d[doff:doff+f[6]]; pos = (doff+f[6]+3)//4*4
    if nm == 'TRAILER!!!': break
    if nm in ('/bin/init_early', '/bin/init_early.orig', '/init'):
        found[nm] = (oct(f[1]), f[6], hashlib.sha256(body).hexdigest()[:16])
    n += 1
print('entries', n)
for k, v in found.items(): print(k, v)
assert '/bin/init_early' in found and '/bin/init_early.orig' in found, 'missing init entries'
print('VALIDATION PASSED')
PY
ls -l "$OUT"

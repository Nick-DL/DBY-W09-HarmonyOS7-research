#!/bin/bash
# Build C5: H7 first-stage test initrd v2 (better logging, pre-mounted trees).
set -eu
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
BI="$ROOT/work/boot-image"
OUT="$ROOT/outputs/candidate-h7-ds1"
STOCKRD=/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/recovery_ramdisk.img
SRC=/var/tmp/w10rd
TREE="$OUT/initramfs"
rm -rf "$OUT"; mkdir -p "$TREE"
CFLAGS="-target aarch64-linux-gnu -nostdlib -static -O2 -fno-stack-protector -fno-builtin -fuse-ld=lld -Wl,-e,_start"
clang $CFLAGS -o "$BI/h7/h7_preinit_v8" "$BI/h7/h7_preinit_v8.c"
ls -l "$BI/h7/h7_preinit_v8"
sha256sum "$BI/h7/h7_preinit_v8" | tee "$OUT/hashes.txt"
cp -a "$SRC/." "$TREE/"
mv "$TREE/bin/init_early" "$TREE/bin/init_early.orig"
cp "$BI/h7/h7_preinit_v8" "$TREE/bin/init_early"
chmod 755 "$TREE/bin/init_early" "$TREE/bin/init_early.orig"
python3 "$BI/pack_initrd.py" "$TREE" /var/tmp/h7-ds1.cpio
gzip -9 -n -c /var/tmp/h7-ds1.cpio > /var/tmp/h7-ds1.cpio.gz
python3 - "$STOCKRD" /var/tmp/h7-ds1.cpio.gz "$OUT/recovery_ramdisk-h7-ds1.img" 37748736 <<'PY'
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
if len(img) > part: raise SystemExit('too large')
img += b'\0' * (part - len(img))
outp.write_bytes(img)
d = gzip.decompress(img[page:page+len(gz)])
assert d[:6] == b'070701'
print(f'page={page} gz={len(gz)} cpio={len(d)} image={len(img)} sha256={hashlib.sha256(img).hexdigest()}')
PY
sha256sum "$OUT/recovery_ramdisk-h7-ds1.img" | tee -a "$OUT/hashes.txt"

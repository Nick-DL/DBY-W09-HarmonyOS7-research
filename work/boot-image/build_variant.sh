#!/bin/bash
# Build a service-pruning variant: build_variant.sh <tag> <killer-target-prefix|empty>
set -eu
TAG="$1"
TARGET="$2"
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
BI="$ROOT/work/boot-image"
H="$BI/h7"
OUT="$ROOT/outputs/candidate-$TAG"
STOCKRD=/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/recovery_ramdisk.img
TREE="$OUT/initramfs"
rm -rf "$OUT"; mkdir -p "$TREE"
CFLAGS="-target aarch64-linux-gnu -nostdlib -static -O2 -fno-stack-protector -fno-builtin -fuse-ld=lld -Wl,-e,_start"
clang $CFLAGS -I"$H" -o "$OUT/init" "$H/h7_preinit_v53.c" 2> "$OUT/compile.log" || { tail -30 "$OUT/compile.log"; exit 1; }
cp "$H/stubs/libinit_bootDetector.z.so" "$TREE/stub_bootdetector.so"
cp "$H/stubs/libh7trace_lite.so" "$TREE/trace_lite.so"
cp "$OUT/init" "$TREE/init"
printf '%s' "$TARGET" > "$TREE/killer-target.txt"
chmod 755 "$TREE/init"
python3 "$BI/pack_initrd.py" "$TREE" /var/tmp/$TAG.cpio
gzip -9 -n -c /var/tmp/$TAG.cpio > /var/tmp/$TAG.cpio.gz
python3 - "$STOCKRD" /var/tmp/$TAG.cpio.gz "$OUT/recovery_ramdisk-$TAG.img" 37748736 <<'PY'
import sys, pathlib, struct, hashlib, gzip
stock = pathlib.Path(sys.argv[1]).read_bytes()
gz = pathlib.Path(sys.argv[2]).read_bytes()
outp = pathlib.Path(sys.argv[3]); part = int(sys.argv[4])
fields = list(struct.unpack_from('<10I', stock, 8))
page = fields[7]
hdr = bytearray(stock[:page])
struct.pack_into('<I', hdr, 16, len(gz))
img = bytes(hdr) + gz
img += b'\0' * (part - len(img))
outp.write_bytes(img)
d = gzip.decompress(img[page:page+len(gz)])
print(f'{outp.name} target={open("/tmp/tgt","w").write("") or sys.argv[0]!s}' if False else f'{outp.name} gz={len(gz)} cpio={len(d)} sha256={hashlib.sha256(img).hexdigest()}')
PY
sha256sum "$OUT/recovery_ramdisk-$TAG.img"

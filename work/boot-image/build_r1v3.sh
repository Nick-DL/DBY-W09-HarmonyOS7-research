#!/bin/bash
# Build R1v3: recovery_ramdisk with mount/capability diagnostic shim.
set -eu
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
BI="$ROOT/work/boot-image"
OUT="$ROOT/outputs/candidate-r1v3"
rm -rf "$OUT"; mkdir -p "$OUT/initrd-root/dev" "$OUT/initrd-root/mnt" "$OUT/initrd-root/proc" "$OUT/initrd-root/tmp"
CFLAGS="-target aarch64-linux-gnu -nostdlib -static -O2 -fno-stack-protector -fno-builtin -fuse-ld=lld -Wl,-e,_start"
clang $CFLAGS -o "$BI/recovery/shim_v3" "$BI/recovery/shim_v3.c"
cp "$BI/recovery/shim_v3" "$OUT/initrd-root/init"
chmod 755 "$OUT/initrd-root/init"
python3 "$BI/make_initrd_image.py" \
  --root "$OUT/initrd-root" \
  --header-from /mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/recovery_ramdisk.img \
  --partition-size 37748736 \
  --out "$OUT/recovery_ramdisk-bringup-r1v3.img" \
  --report "$OUT/report.json" | tail -5
sha256sum "$OUT/recovery_ramdisk-bringup-r1v3.img" | tee "$OUT/sha256sums.txt"

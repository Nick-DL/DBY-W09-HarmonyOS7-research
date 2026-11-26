#!/bin/bash
# Build R1v2: recovery_ramdisk with the BCB-clearing, misc-logging shim.
set -eu
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
BI="$ROOT/work/boot-image"
OUT="$ROOT/outputs/candidate-r1v2"
rm -rf "$OUT"; mkdir -p "$OUT/initrd-root/dev" "$OUT/initrd-root/mnt"
CFLAGS="-target aarch64-linux-gnu -nostdlib -static -O2 -fno-stack-protector -fno-builtin -fuse-ld=lld -Wl,-e,_start"
clang $CFLAGS -o "$BI/recovery/shim_v2" "$BI/recovery/shim_v2.c"
cp "$BI/recovery/shim_v2" "$OUT/initrd-root/init"
chmod 755 "$OUT/initrd-root/init"
python3 "$BI/make_initrd_image.py" \
  --root "$OUT/initrd-root" \
  --header-from /mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/recovery_ramdisk.img \
  --partition-size 37748736 \
  --out "$OUT/recovery_ramdisk-bringup-r1v2.img" \
  --report "$OUT/report.json" | tee "$OUT/build-report.txt"
sha256sum "$OUT/recovery_ramdisk-bringup-r1v2.img" "$BI/recovery/shim_v2" "$BI/recovery/preinit_diag" | tee "$OUT/sha256sums.txt"
ls -l "$OUT"

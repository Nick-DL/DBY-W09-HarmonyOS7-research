#!/bin/bash
# Control test: build recovery.img with the *stock boot.img kernel* (a modified but
# vendor-built image) to see whether the bootloader rejects modified recovery images.
set -eu
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
OUT="$ROOT/outputs/candidate-control"
mkdir -p "$OUT"
PKG=/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images
python3 "$ROOT/work/boot-image/parse_huawei_boot.py" "$PKG/boot.img" /var/tmp/parse-stockboot >/dev/null
python3 "$ROOT/work/boot-image/build_kernel_bootimg.py" \
  --stock "$PKG/recovery.img" \
  --kernel /var/tmp/parse-stockboot/kernel.bin \
  --out "$OUT/recovery-control-stockkernel.img" \
  --partition-size 100663296 \
  --report "$OUT/report.json" | tail -12
sha256sum "$OUT/recovery-control-stockkernel.img" | tee "$OUT/sha256sums.txt"
ls -l "$OUT"

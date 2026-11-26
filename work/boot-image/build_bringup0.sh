#!/bin/bash
# Build bringup-0 candidate for DBY-W09: compile shim + stage2 and repack the
# stock `ramdisk` partition image. Run inside WSL:
#   wsl -d Ubuntu -u root -- bash /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/build_bringup0.sh
set -eu
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
BI="$ROOT/work/boot-image"
OUT="$ROOT/outputs/candidate-bringup0"
STOCK=/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/ramdisk.img
mkdir -p "$OUT"

CFLAGS="-target aarch64-linux-gnu -nostdlib -static -O2 -fno-stack-protector -fno-builtin -fuse-ld=lld -Wl,-e,_start"

echo "== build shim =="
clang $CFLAGS -o "$BI/shim/shim" "$BI/shim/shim.c"

echo "== build stage2 probe =="
clang $CFLAGS -o "$BI/stage2/stage2" "$BI/stage2/stage2_probe.c"

echo "== repack ramdisk image =="
python3 "$BI/make_ramdisk_image.py" \
  --stock "$STOCK" \
  --shim "$BI/shim/shim" \
  --out "$OUT/bringup0-ramdisk.img" \
  --report "$OUT/bringup0-ramdisk-report.json" | tee "$OUT/build-report.txt"

echo "== validate repacked image =="
python3 "$BI/validate_ramdisk_image.py" "$OUT/bringup0-ramdisk.img" \
  --expect-aninit-sha "$(python3 -c "import json;print(json.load(open('$OUT/bringup0-ramdisk-report.json'))['stock_init_sha256'])")" \
  --expect-init-sha "$(sha256sum "$BI/shim/shim" | cut -d' ' -f1)" | tee -a "$OUT/build-report.txt"

echo "== sizes =="
ls -l "$OUT"
sha256sum "$OUT/bringup0-ramdisk.img" "$BI/shim/shim" "$BI/stage2/stage2" | tee "$OUT/sha256sums.txt"

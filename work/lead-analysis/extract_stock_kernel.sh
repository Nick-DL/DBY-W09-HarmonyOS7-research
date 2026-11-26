#!/bin/bash
# Extract the stock kernel from boot.img and grep watchdog-related strings.
set -eu
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
BI="$ROOT/work/boot-image"
OUT=/var/tmp/stock-kernel
mkdir -p "$OUT"
PKG=/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images
if [ ! -f "$OUT/Image.gz" ]; then
  python3 "$BI/parse_huawei_boot.py" "$PKG/boot.img" "$OUT/parse" >/dev/null
  cp "$OUT/parse/kernel.bin" "$OUT/Image.gz"
fi
ls -l "$OUT/Image.gz"
gzip -dc "$OUT/Image.gz" > "$OUT/Image"
ls -l "$OUT/Image"
echo "=== watchdog-related strings in kernel ==="
strings -a "$OUT/Image" | grep -iE 'power_watchdog|hw_shutdown_watchdog|msm_.*pet|pet_wdog|watchdog_v2|init_watchdog|hungtask_userlist|shutdown_watchdog' | sort -u | head -60

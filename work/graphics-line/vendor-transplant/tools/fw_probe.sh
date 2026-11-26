#!/bin/bash
set -u
IMG=/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/vendor-transplant/raw
mkdir -p "$OUT"

echo "=== image headers / types ==="
for f in eng_vendor.img recovery_vendor.img preas.img preavs.img preload.img super.img cache.img; do
  p="$IMG/$f"
  [ -f "$p" ] || { echo "MISSING $f"; continue; }
  echo "---- $f"
  file "$p" 2>/dev/null
  # first 16 bytes hex
  xxd -l 16 "$p" 2>/dev/null
  # ext4 magic at offset 1080
  if [ "$(dd if="$p" bs=2 skip=540 count=1 2>/dev/null | xxd -p)" = "53ef" ]; then
    echo "  EXT4 magic: YES"
    debugfs -R 'ls -l /' "$p" 2>/dev/null | head -25
    debugfs -R 'ls -l /lib64' "$p" 2>/dev/null | head -25
  fi
  # LP metadata magic checks
  for off in 0 4096; do
    m=$(dd if="$p" bs=1 skip=$off count=8 2>/dev/null | xxd -p)
    echo "  off=$off magic=$m"
  done
done

echo
echo "=== ext4 recovery_vendor/eng_vendor: graphics libs? ==="
for f in eng_vendor.img recovery_vendor.img; do
  p="$IMG/$f"
  [ -f "$p" ] || continue
  echo "---- $f"
  for d in /lib64 /vendor/lib64 /lib64/hw /vendor/lib64/hw /lib64/egl /vendor/lib64/egl; do
    echo "   [$d]"
    debugfs -R "ls $d" "$p" 2>/dev/null | head -40
  done
done

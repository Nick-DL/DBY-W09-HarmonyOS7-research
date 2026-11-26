#!/bin/bash
# Probe erofs images: single-file extraction behaviour + directory listings.
set -u
BASE=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
OUT=/var/tmp/h7-abi-audit/probe
rm -rf "$OUT"; mkdir -p "$OUT"
IMG=$BASE/system.img

echo "=== fsck.erofs extract /system/bin/init ==="
fsck.erofs --path=/system/bin/init --extract="$OUT/ext1" --overwrite "$IMG" 2>&1 | tail -3
find "$OUT/ext1" -type f 2>/dev/null | head -5
echo "=== dump.erofs --path inode ==="
dump.erofs --path=/system/bin/init "$IMG" 2>&1 | head -20
echo "=== try nid ls ==="
NID=$(dump.erofs --path=/system/bin/init "$IMG" 2>/dev/null | sed -n 's/^NID: \([0-9]*\).*/\1/p' | head -1)
echo "nid=[$NID]"
dump.erofs --nid="$NID" "$IMG" 2>&1 | head -8
echo "=== try path ls syntax 2 ==="
dump.erofs --ls --path=/system/bin "$IMG" 2>&1 | head -8
echo "=== try path ls syntax 3 ==="
dump.erofs --path=/system/bin --ls "$IMG" 2>&1 | head -8

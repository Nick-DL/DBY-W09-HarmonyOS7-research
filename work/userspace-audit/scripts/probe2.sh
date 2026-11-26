#!/bin/bash
set -u
BASE=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
OUT=/var/tmp/h7-abi-audit/probe
IMG=$BASE/system.img
echo "=== ext1 tree ==="
find "$OUT/ext1" 2>/dev/null
echo "=== retry extract to ext2 ==="
rm -rf "$OUT/ext2"; mkdir -p "$OUT/ext2"
fsck.erofs --path=/system/bin/init --extract="$OUT/ext2" --overwrite --preserve "$IMG"; echo "rc=$?"
find "$OUT/ext2" -type f 2>/dev/null
echo "=== stat ==="
ls -la "$OUT/ext2" 2>/dev/null
echo "=== vendor bin listing ==="
dump.erofs --ls --path=/vendor/bin "$BASE/vendor.img" 2>&1 | head -80

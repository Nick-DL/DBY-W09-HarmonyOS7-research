#!/bin/bash
set -u
BASE=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
echo "=== file magic ==="
file "$BASE/ramdisk.img" "$BASE/boot.img" "$BASE/system.img" "$BASE/vendor.img"
echo "=== ramdisk.img head hexdump ==="
xxd -l 128 "$BASE/ramdisk.img"
echo "=== strings markers in ramdisk ==="
strings -n 6 "$BASE/ramdisk.img" | head -40
echo "=== end"

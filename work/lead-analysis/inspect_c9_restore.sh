#!/bin/bash
# Inspect C9 result and restore stock recovery_ramdisk.
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-c9
mkdir -p "$OUT"
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/h7-firststage.log'" > "$OUT/device-firststage.log" 2>/dev/null || true
"$ADB" -s $S shell "su --no-pty -c 'dd if=/dev/block/by-name/misc bs=4096 skip=16 count=8 2>/dev/null'" > "$OUT/misc-region.bin" 2>/dev/null || true
echo "=== firststage tail (strings) ==="
strings -a "$OUT/device-firststage.log" | tail -20
echo "=== misc region strings ==="
strings -a "$OUT/misc-region.bin" | head -50
echo "=== restore stock recovery_ramdisk ==="
"$ADB" -s $S shell "su --no-pty -c 'dd if=/data/h7-bringup/rollback/recovery_ramdisk-stock.img of=/dev/block/by-name/recovery_ramdisk bs=1048576 conv=fsync; sync; sha256sum /dev/block/by-name/recovery_ramdisk /dev/block/by-name/boot /dev/block/by-name/ramdisk /dev/block/by-name/dtbo'" 2>/dev/null

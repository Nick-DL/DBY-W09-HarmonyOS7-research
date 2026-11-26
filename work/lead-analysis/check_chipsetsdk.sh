#!/bin/bash
S=/var/tmp/w10sys/system/lib64
echo "=== chipset-sdk-sp hdi files ==="
ls -l "$S/chipset-sdk-sp/libhdi.z.so" "$S/chipset-sdk-sp/libhdi_base.z.so" 2>&1
echo "=== all symlinks in platformsdk pointing to chipset-sdk-sp ==="
ls -l "$S/platformsdk" | grep chipset-sdk-sp | head -20
echo "=== file sizes/heads ==="
for f in "$S/chipset-sdk-sp/libhdi.z.so" "$S/chipset-sdk-sp/libhdi_base.z.so"; do
  [ -f "$f" ] && { ls -l "$f"; xxd -l 32 "$f"; }
done
echo "=== count files in chipset-sdk-sp ==="
ls "$S/chipset-sdk-sp" 2>/dev/null | wc -l

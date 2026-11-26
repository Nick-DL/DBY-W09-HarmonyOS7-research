#!/bin/bash
S=/var/tmp/w10sys/system/lib64
echo "=== libhdi/libddgr presence ==="
ls -l "$S/libhdi.z.so" "$S/libhdi_base.z.so" "$S/libddgr.z.so" "$S/platformsdk/libhdi.z.so" "$S/platformsdk/libhdi_base.z.so" 2>&1
echo "=== symlink targets ==="
for f in "$S/libhdi.z.so" "$S/libhdi_base.z.so" "$S/libddgr.z.so"; do
  [ -e "$f" ] && readlink -f "$f"
done
echo "=== hdi dirs ==="
ls "$S" | grep -i hdi | head

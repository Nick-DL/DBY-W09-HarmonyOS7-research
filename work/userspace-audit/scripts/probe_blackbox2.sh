#!/bin/bash
set -u
K=/var/tmp/matepad11-kernel4-reference
echo "=== callers of rb_sreason_set/rb_mreason_set ==="
grep -rn 'rb_sreason_set\|rb_mreason_set' "$K" --include='*.c' --include='*.h' | head -30
echo
echo "=== bbox user interface (sysfs/proc/misc) ==="
grep -rn 'DEVICE_ATTR\|device_create\|misc_register\|proc_create\|debugfs_create\|class_create\|sysfs_create' "$K/drivers/blackbox" --include='*.c' --include='*.h' | head -50
echo
echo "=== blackbox platform Kconfig ==="
cat "$K/drivers/blackbox/platform/Kconfig" 2>/dev/null | head -80
echo
echo "=== files in blackbox ==="
find "$K/drivers/blackbox" -type f | head -30
echo
echo "=== system_adapter.c tail (400-520) ==="
sed -n '400,520p' "$K/drivers/blackbox/platform/system_adapter.c" 2>/dev/null

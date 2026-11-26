#!/system/bin/sh
# Check hguard / hungtask kernel interfaces on DBY.
set -u
echo "=== /proc/sys/hguard ==="
ls -l /proc/sys/hguard 2>&1
cat /proc/sys/hguard/user_list 2>&1 | head -5
echo "=== /proc/sys/hungtask? ==="
ls -l /proc/sys/ 2>/dev/null | grep -iE 'hguard|hung|watch|bootfail'
echo "=== /sys/kernel dirs ==="
ls /sys/kernel/ 2>/dev/null | head -30
echo "=== dmesg hguard ==="
dmesg 2>/dev/null | grep -iE 'hguard|hungtask' | head -10

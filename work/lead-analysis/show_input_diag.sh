#!/system/bin/sh
echo "=== input-diag.txt ==="
cat /cache/h7-bringup/input-diag.txt 2>/dev/null
echo "=== oobe touch (tail) ==="
grep -a "oobe touch" /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | tail -3

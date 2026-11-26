#!/system/bin/sh
echo "=== oobe probe/fallback/touch lines ==="
grep -a -E 'oobe probe|oobe mt fallback|oobe touch devs' /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | head -25

#!/system/bin/sh
echo "=== oprobe lines (unique-ish) ==="
grep -a -E 'oprobe|oobe touch devs' /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | tail -40

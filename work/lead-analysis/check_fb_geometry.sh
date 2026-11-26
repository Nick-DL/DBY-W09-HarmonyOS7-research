#!/system/bin/sh
echo "=== fb mlog lines in h7-ds.log ==="
grep -a -E "fb " /cache/h7-bringup/h7-ds.log 2>/dev/null | head -12
echo "=== fb mlog in kmsg capture ==="
grep -a -E "H7MLOG.*fb" /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | head -12
echo "=== misc ring H7MLOG fb ==="
grep -a -E "H7MLOG.*fb" /misc 2>/dev/null | head -12
echo "=== fb0 sysfs (Android, same kernel) ==="
cat /sys/class/graphics/fb0/virtual_size 2>/dev/null
cat /sys/class/graphics/fb0/stride 2>/dev/null
cat /sys/class/graphics/fb0/bits_per_pixel 2>/dev/null

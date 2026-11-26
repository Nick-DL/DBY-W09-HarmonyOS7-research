#!/system/bin/sh
echo "=== /proc/bbox ==="
ls -l /proc/bbox 2>/dev/null
head -c 4000 /proc/bbox 2>/dev/null
echo
echo "=== bbox related nodes ==="
ls /proc | grep -i -E "bbox|bootfail|hisi|hiview|reset" | head
ls /sys/kernel | grep -i -E "bbox|bootfail|reset" | head

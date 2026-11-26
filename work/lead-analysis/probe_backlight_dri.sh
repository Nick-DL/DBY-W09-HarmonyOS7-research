#!/system/bin/sh
echo "=== /sys/class/backlight ==="
ls -l /sys/class/backlight 2>&1
for d in /sys/class/backlight/*/; do
  echo "--- $d"
  for f in brightness max_brightness type; do
    echo -n "$f="; cat "$d/$f" 2>&1
  done
done
echo "=== /sys/class/graphics ==="
ls -l /sys/class/graphics 2>&1
echo "=== /dev/dri ==="
ls -l /dev/dri 2>&1
echo "=== lcd_kit sysfs/debugfs ==="
ls /sys/kernel/lcd_kit 2>&1 | head
ls /sys/module/lcd_kit 2>&1 | head

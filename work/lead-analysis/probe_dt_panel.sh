#!/system/bin/sh
echo "=== DT panel-type properties ==="
find /sys/firmware/devicetree/base -name 'qcom,mdss-dsi-panel-type' 2>/dev/null | head -5 | while read f; do
  echo "--- $f"; cat "$f" 2>/dev/null; echo
done
echo "=== DT nodes mentioning debussy ==="
grep -rl 'debussy' /sys/firmware/devicetree/base 2>/dev/null | head -10
echo "=== DT lcd-kit nodes ==="
find /sys/firmware/devicetree/base -type d -name '*lcd*' 2>/dev/null | head -10
echo "=== /proc/cmdline panel ==="
grep -o 'lcd_kit[^ ]*' /proc/cmdline
echo "=== debugfs dri (Android may not mount) ==="
ls /sys/kernel/debug/dri 2>&1 | head -5
ls /sys/kernel/debug 2>&1 | head -5

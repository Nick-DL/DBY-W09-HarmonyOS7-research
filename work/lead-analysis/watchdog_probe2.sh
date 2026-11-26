#!/system/bin/sh
# Inspect Huawei watchdog misc devices and module params.
set -u
for n in power_watchdog hw_shutdown_watchdog; do
  echo "=== /dev/misc node $n ==="
  cat /sys/class/misc/$n/dev 2>/dev/null
  cat /sys/class/misc/$n/index 2>/dev/null
  ls -l /sys/class/misc/$n/ 2>/dev/null
  ls -l /dev/$n 2>/dev/null
done
echo "=== watchdog_v2 module ==="
ls /sys/module/watchdog_v2/ 2>/dev/null
ls /sys/module/watchdog_v2/parameters/ 2>/dev/null
for f in /sys/module/watchdog_v2/parameters/*; do echo "--- $f"; cat "$f" 2>/dev/null; done
echo "=== huawei_charger shutdown_watchdog ==="
cat /sys/devices/platform/qcom,huawei_charger/shutdown_watchdog 2>/dev/null
ls /sys/devices/platform/qcom,huawei_charger/ 2>/dev/null

#!/system/bin/sh
# Gather misc device numbers and loop config (read-only).
set -u
for n in access_token_id dsm dubai hw_random device-mapper ashmem ion uinput uhid; do
  printf '%s=' "$n"; cat "/sys/class/misc/$n/dev" 2>/dev/null || echo "missing"
done
echo "=== loop control / config ==="
cat /proc/config.gz 2>/dev/null | gunzip 2>/dev/null | grep -E 'CONFIG_BLK_DEV_LOOP' || echo "no config.gz"
echo "=== android loop nodes ==="
ls -l /dev/block/loop0 /dev/block/loop1 2>/dev/null
cat /sys/class/block/loop0/dev /sys/class/block/loop1/dev 2>/dev/null
echo "=== debug kernel hints ==="
cat /proc/sys/kernel/panic_on_oops /proc/sys/kernel/panic_on_warn /proc/sys/kernel/panic 2>/dev/null
echo "=== watchdog devices ==="
ls /dev/watchdog* 2>/dev/null; ls /sys/class/watchdog 2>/dev/null
cat /sys/devices/virtual/misc/watchdog/dev 2>/dev/null || true

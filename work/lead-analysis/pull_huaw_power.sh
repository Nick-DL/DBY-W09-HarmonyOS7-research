#!/system/bin/sh
# Pull hwpged/watchdogd/libpowergenie and check tracing tools.
set -u
cp /system/bin/hwpged /data/local/tmp/hwpged.bin 2>/dev/null && echo "hwpged copied"
cp /system/bin/watchdogd /data/local/tmp/watchdogd.bin 2>/dev/null && echo "watchdogd copied"
cp /system/lib64/libpowergenie_native3.so /data/local/tmp/libpowergenie.so 2>/dev/null && echo "lib copied"
ls -l /data/local/tmp/hwpged.bin /data/local/tmp/watchdogd.bin /data/local/tmp/libpowergenie.so 2>/dev/null
echo "=== strace available? ==="
command -v strace /system/bin/strace 2>/dev/null
echo "=== hwpged running? ==="
ps -A 2>/dev/null | grep -E 'hwpged|watchdog|powergenie' | head
echo "=== strings context in hwpged ==="
strings -a /system/bin/hwpged 2>/dev/null | grep -iE 'watchdog|/dev/|power_watch' | head -20

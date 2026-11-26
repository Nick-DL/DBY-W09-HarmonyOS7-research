#!/system/bin/sh
# Analyze stock recovery kernel log (kmsg-recovery.txt) for watchdog events.
set -u
F=/cache/h7-bringup/kmsg-recovery.txt
ls -l "$F"
echo "=== watchdog/bark lines ==="
grep -a -E 'wdog|watchdog|bark|snarl|panic|reboot' "$F" | tail -40
echo "=== last lines ==="
tail -c 4000 "$F" | tr '\0' '\n' | tail -40

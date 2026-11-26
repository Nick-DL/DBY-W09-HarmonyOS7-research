#!/system/bin/sh
echo "=== ds84 kmsg tail strings (last 60) ==="
tail -c 12000 /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | strings | tail -60
echo "=== watchdog/panic/oops mentions ==="
strings /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | grep -a -i -E 'panic|oops|watchdog|hungtask|bark|snarl|reboot|fatal|abort' | tail -30
echo "=== root-render.log ==="
strings /cache/h7-bringup/root-render.log 2>/dev/null | head -20
echo "=== hilog tail ==="
strings /cache/h7-bringup/hilog.txt 2>/dev/null | tail -30

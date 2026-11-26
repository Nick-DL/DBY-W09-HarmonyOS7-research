#!/system/bin/sh
echo "=== rawtrace head 35 ==="
cat /cache/h7-bringup/rawtrace.txt 2>/dev/null | head -35
echo "=== kmsg panic keywords (ds99) ==="
strings /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | grep -a -iE 'panic|Oops|BUG:|Call trace|Unable to handle|watchdog|bark|snarl|fault' | tail -20
echo "=== last kmsg lines ==="
tail -c 3000 /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | strings | tail -20

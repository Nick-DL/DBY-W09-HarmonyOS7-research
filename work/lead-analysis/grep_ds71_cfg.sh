#!/system/bin/sh
F=/cache/h7-bringup/h7-kmsg-ds.txt
echo "=== h7bringup mentions ==="
grep -a 'h7bringup' "$F" | head -5
echo "=== param helper mentions ==="
grep -a 'param helper' "$F" | head -5
echo "=== h7.start.test mentions ==="
grep -a 'h7.start.test' "$F" | head -5
echo "=== custom cfg count ==="
grep -a -c 'custom h7bringup' "$F"
cat /cache/h7-bringup/param-test.log 2>/dev/null

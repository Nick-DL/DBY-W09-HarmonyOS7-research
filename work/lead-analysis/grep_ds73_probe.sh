#!/system/bin/sh
F=/cache/h7-bringup/h7-kmsg-ds.txt
echo "=== H7PROBE markers ==="
grep -a -c 'H7PROBE' "$F"
grep -a 'H7PROBE' "$F" | head -10
echo "=== h7probe pid / harness lines ==="
grep -a -E 'h7probe|harness' "$F" | head -10
echo "=== last kmsg lines around 20-40s ==="
grep -a '09:37:' "$F" | tail -25

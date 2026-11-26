#!/system/bin/sh
F=/data/local/tmp/tr4.log
T=/data/local/tmp/tr4.txt
strings "$F" > "$T"
echo "=== tail 25 ==="
tail -25 "$T"
echo "=== signal/maps lines ==="
grep -aE 'signal|maps:|trace:' "$T" | head -10

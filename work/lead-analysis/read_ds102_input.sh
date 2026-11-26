#!/system/bin/sh
echo "=== input-bringup-status.txt ==="
cat /cache/h7-bringup/input-bringup-status.txt 2>/dev/null
echo "=== kmsg IB/oobe lines ==="
grep -a -E 'IB:|oobe start|oobe touch|oobe page' /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | tail -20

#!/system/bin/sh
echo "=== vdi-selftest.log ==="
cat /cache/h7-bringup/vdi-selftest.log 2>/dev/null
echo
echo "=== kmsg vdi lines ==="
grep -a -E 'vdi|selftest' /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | tail -20
echo "=== preinit-status tail ==="
tail -25 /cache/h7-bringup/preinit-status.txt 2>/dev/null

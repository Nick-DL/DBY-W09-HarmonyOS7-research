#!/system/bin/sh
echo "=== vdi-selftest.log ==="
cat /cache/h7-bringup/vdi-selftest.log 2>/dev/null
echo
echo "=== preinit-status vdi lines ==="
grep -a 'vdi' /cache/h7-bringup/preinit-status.txt 2>/dev/null | tail -30
echo "=== kmsg vdi lines (late capture) ==="
grep -a -E 'vdi|selftest' /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | tail -20

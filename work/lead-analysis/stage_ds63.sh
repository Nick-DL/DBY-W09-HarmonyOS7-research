#!/system/bin/sh
echo "=== status ==="
cat /cache/h7-bringup/preinit-status.txt 2>/dev/null
echo "=== kmsg tail ==="
tail -c 2000 /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | tr -c '[:print:]\n' ' '
echo
echo "=== kmsg size ==="
ls -l /cache/h7-bringup/h7-kmsg-ds.txt

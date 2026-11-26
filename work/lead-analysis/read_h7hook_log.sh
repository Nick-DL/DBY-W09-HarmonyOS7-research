#!/system/bin/sh
echo "=== /cache/h7hook.log ==="
ls -l /cache/h7hook.log 2>/dev/null
tail -c 6000 /cache/h7hook.log 2>/dev/null | tr -c '[:print:]\n' ' '
echo
echo "=== head ==="
head -c 3000 /cache/h7hook.log 2>/dev/null | tr -c '[:print:]\n' ' '

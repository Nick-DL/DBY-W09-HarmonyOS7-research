#!/system/bin/sh
F=/cache/h7-bringup/h7-kmsg-ds.txt
echo "=== parse/service errors ==="
grep -a -E 'parse config|Service error|h7bringup|ParseInitCfg|Invalid service|cfg' "$F" 2>/dev/null | tail -30
echo "=== all [pid=1][Init] lines after 20s ==="
grep -a 'pid=1' "$F" 2>/dev/null | tail -30

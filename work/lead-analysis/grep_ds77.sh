#!/system/bin/sh
F=/cache/h7-bringup/h7-kmsg-ds.txt
echo "=== ServiceStart / sandbox / para ==="
grep -a -E 'ServiceStart|sandbox|ohos.para|Failed to get sandbox|Service .* start failed' "$F" 2>/dev/null | tail -40
echo "=== children snapshot (last) ==="
tail -c 4000 /cache/h7-bringup/h7-snap-ds.txt 2>/dev/null | tr -c '[:print:]\n' ' '
echo
echo "=== filtered para marker ==="
grep -a 'ohos.para' "$F" 2>/dev/null | head -5

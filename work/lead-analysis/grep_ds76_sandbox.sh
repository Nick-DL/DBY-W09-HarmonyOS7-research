#!/system/bin/sh
F=/cache/h7-bringup/h7-kmsg-ds.txt
echo "=== sandbox / mount / service logs ==="
grep -a -i -E 'sandbox|mount namespace|Service warning|Sandbox|mksandbox|/mnt/sandbox' "$F" 2>/dev/null | tail -40
echo "=== ServiceStart / Service error / failed lines (all) ==="
grep -a -E 'ServiceStart|Service error|Service .* start failed|Failed to get' "$F" 2>/dev/null | tail -40
echo "=== count ==="
grep -a -c 'ServiceStart' "$F" 2>/dev/null

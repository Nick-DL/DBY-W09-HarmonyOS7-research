#!/bin/bash
L=/var/tmp/w10sys/system/lib64/init/libselinuxadp.z.so
echo "=== file ==="; ls -l "$L"; file "$L"
echo "=== NEEDED ==="
readelf -dW "$L" 2>/dev/null | grep -E 'NEEDED|SONAME' | head -20
echo "=== dynamic symbols (FUNC) ==="
readelf -Ws "$L" 2>/dev/null | awk '$4=="FUNC"{print $8}' | grep -v '^$' | sort -u | head -40
echo "=== strings markers offsets ==="
grep -abo 'main, load_policy failed' "$L" | head -3
grep -abo 'Security getenforce failed' "$L" | head -3
grep -abo 'load_policy' "$L" | head -10
echo "=== sections ==="
readelf -SW "$L" 2>/dev/null | head -25

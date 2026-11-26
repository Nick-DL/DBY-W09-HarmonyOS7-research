#!/bin/bash
S=/var/tmp/w10sys
echo "=== find libselinux ==="
find "$S" -name 'libselinux.z.so' -o -name 'libselinux*.so' 2>/dev/null | head -10
L=$(find "$S" -name 'libselinux.z.so' | head -1)
echo "L=$L"
ls -l "$L"; file "$L"
echo "=== symbols getenforce/is_selinux_enabled ==="
readelf -Ws "$L" 2>/dev/null | grep -E 'getenforce|is_selinux_enabled|selinux_mkload_policy|security_getenforce' | head -10
echo "=== sections mapping ==="
readelf -SW "$L" 2>/dev/null | grep -E '\.text|\.rodata' | head -5

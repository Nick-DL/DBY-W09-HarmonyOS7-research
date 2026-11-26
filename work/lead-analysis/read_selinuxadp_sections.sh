#!/bin/bash
set -u
F=/var/tmp/w10sys/system/lib64/init/libselinuxadp.z.so
echo "=== sections (interesting) ==="
llvm-readelf -S "$F" 2>/dev/null | head -40
echo
echo "=== dynamic NEEDED / INIT ==="
llvm-readelf -d "$F" 2>/dev/null | head -30
echo
echo "=== raw strings with offset for plugin/init ==="
strings -a -t x "$F" | grep -a -E 'module_engine|plugin|init_module|OHOS_MODULE|SelinuxAdapter|Register' | head -20

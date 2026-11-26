#!/bin/bash
set -u
A=/var/tmp/w10sys/system/bin/init
echo "=== init binary UND symbols mentioning selinux/security ==="
llvm-readelf -s --dyn-syms "$A" 2>/dev/null | grep -E ' UND ' | grep -i -E 'selinux|setexeccon|setcon|restorecon|security_|getenforce|setfscreatecon|setsockcreatecon|freecon|getcon' | head -30
echo
echo "=== ldd-path config ==="
ls /var/tmp/w10sys/system/etc/ld-musl-aarch64.path 2>/dev/null && cat /var/tmp/w10sys/system/etc/ld-musl-aarch64.path 2>/dev/null | head -10
echo
echo "=== libselinux paths in donor ==="
ls -l /var/tmp/w10sys/system/lib64/platformsdk/libselinux.z.so /var/tmp/w10sys/system/lib64/libselinux.z.so 2>/dev/null

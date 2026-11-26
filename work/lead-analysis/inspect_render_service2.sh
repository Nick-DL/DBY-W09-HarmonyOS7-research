#!/bin/bash
set -u
F=/var/tmp/w10sys/system/bin/render_service
echo "=== NEEDED ==="
llvm-readelf -d "$F" 2>/dev/null | grep NEEDED | head -25
echo
echo "=== flag/gpu-related strings ==="
strings -a "$F" | grep -a -E '^--|^-|gpu|GPU|egl|EGL|mali|disable|no_gpu' | head -40
echo
echo "=== cfg ==="
cat /var/tmp/w10sys/system/etc/init/graphic.cfg 2>/dev/null | head -80

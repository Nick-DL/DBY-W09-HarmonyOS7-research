#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
root=$PWD/work/composer-probe-root
if [ "${1:-}" = service ]; then
    shift
    exec timeout 12 qemu-aarch64 "$@" -L "$root" \
        -E "LD_LIBRARY_PATH=$root/lib64:$root/vendor/lib64" \
        "$root/system/bin/sa_main" "$root/system/profile/multimodalinput.json"
fi
timeout 12 qemu-aarch64 -L "$root" \
    -E "LD_LIBRARY_PATH=$root/lib64:$root/vendor/lib64" \
    work/mmi_loader_probe "$root/lib64/libmmi-server.z.so"

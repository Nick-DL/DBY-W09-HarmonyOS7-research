#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
root=$PWD/work/composer-probe-root
timeout 8 qemu-aarch64 "$@" -L "$root" \
    -E "LD_LIBRARY_PATH=$root/lib64:$root/vendor/lib64" \
    work/composer_wrapper_probe "$root/lib64/libdisplay_composer_hdi_impl_1.5.z.so"

#!/bin/bash
# Build the DBY display VDI prototype with host clang (aarch64 freestanding).
# Link the VDIs to the donor libc++ for C++ allocation across HDI boundaries.
set -euo pipefail
P="$(cd "$(dirname "$0")" && pwd)"
OUT="$P/build"
if [ "${DBY_TRACE:-0}" = "1" ]; then
    OUT="$P/build-trace"
fi
mkdir -p "$OUT"

CC=${CC:-clang++}
TARGET=${TARGET:-aarch64-linux-gnu}
DONOR_CXX=${DONOR_CXX:-"$P/../../composer-probe-root/lib64/libc++.so"}
test -f "$DONOR_CXX"
FLAGS="--target=$TARGET -ffreestanding -nostdinc -nostdlib -nostdinc++ -fno-exceptions -fno-rtti -fno-stack-protector -fno-builtin -O2 -Wall -Wextra -Wno-unused-parameter -Wno-unused-function -I$P/include"
if [ "${DBY_TRACE:-0}" = "1" ]; then
    FLAGS="$FLAGS -DDBY_TRACE"
fi
if [ "${DBY_REPLAY_HOTPLUG:-0}" = "1" ]; then
    FLAGS="$FLAGS -DDBY_REPLAY_HOTPLUG"
fi

echo "== regenerate ABI header/stubs =="
python3 "$P/tools/gen_composer_abi.py"

echo "== build libdisplay_composer_vdi_impl.z.so =="
$CC $FLAGS -fPIC -shared \
    -Wl,-soname,libdisplay_composer_vdi_impl.z.so \
    -Wl,--allow-shlib-undefined -Wl,--no-undefined-version -Wl,-z,defs \
    -o "$OUT/libdisplay_composer_vdi_impl.z.so" \
    "$P/src/composer_dby.cpp" "$P/src/drm_backend.cpp" "$DONOR_CXX"

echo "== build libdisplay_buffer_vdi_impl.z.so =="
$CC $FLAGS -fPIC -shared \
    -Wl,-soname,libdisplay_buffer_vdi_impl.z.so \
    -Wl,--allow-shlib-undefined -Wl,--no-undefined-version -Wl,-z,defs \
    -o "$OUT/libdisplay_buffer_vdi_impl.z.so" \
    "$P/src/buffer_vdi_dby.cpp" "$P/src/drm_backend.cpp" "$DONOR_CXX"

echo "== build selftest (static) =="
$CC $FLAGS -static -Wl,-e,_start \
    -o "$OUT/dby_vdi_selftest" \
    "$P/selftest/selftest.cpp" "$P/src/drm_backend.cpp"

echo "== ABI / ELF checks =="
python3 "$P/tools/check_abi.py" | tee "$OUT/abi-verify.txt"

echo "== sha256 =="
cd "$OUT"
sha256sum libdisplay_composer_vdi_impl.z.so libdisplay_buffer_vdi_impl.z.so dby_vdi_selftest | tee SHA256SUMS.txt
echo "== done: $OUT =="

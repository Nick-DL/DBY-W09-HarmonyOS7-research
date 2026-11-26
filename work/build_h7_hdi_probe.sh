#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
clang++ --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib \
    -fno-builtin -fno-stack-protector -fno-exceptions -fno-rtti \
    -Wall -Wextra -O2 -fPIE -pie \
    -Wl,-e,_start -Wl,-z,max-page-size=4096 -Wl,--allow-shlib-undefined \
    -Wl,--dynamic-linker=/lib/ld-musl-aarch64.so.1 \
    work/runtime_entry.S work/h7_hdi_probe.cpp \
    -Lwork/loader-test-root/lib64 -l:libc.so \
    -Lwork/composer-probe-root/lib64 -l:libcomposer.z.so \
    -o work/h7_hdi_probe
sha256sum work/h7_hdi_probe
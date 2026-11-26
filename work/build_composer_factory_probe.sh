#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
probe=${1:-composer_factory_probe}
clang --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -fno-builtin \
    -fno-stack-protector -fPIE -pie -Wl,-e,_start -Wl,-z,max-page-size=4096 \
    -Wl,--dynamic-linker=/lib/ld-musl-aarch64.so.1 \
    work/runtime_entry.S "work/$probe.c" \
    -Lwork/loader-test-root/lib64 -l:libc.so -o "work/$probe"
llvm-readelf -l -d "work/$probe"

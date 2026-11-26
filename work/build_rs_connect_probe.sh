#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
clang++ --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib \
    -fno-builtin -fno-stack-protector -Wall -Wextra -Werror -O2 -fPIE -pie \
    -Wl,-e,_start -Wl,-z,max-page-size=4096 \
    -Wl,--dynamic-linker=/lib/ld-musl-aarch64.so.1 \
    work/runtime_entry.S work/rs_connect_to_render_probe.cpp \
    -Lwork/loader-test-root/lib64 -l:libc.so -o work/rs_connect_to_render_probe

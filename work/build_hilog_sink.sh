#!/bin/sh
# Build the lab hilog sink as an H7-compatible static-ish musl PIE.
set -eu
cd "$(dirname "$0")/.."
clang --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib \
    -fno-builtin -fno-stack-protector -Wall -Wextra -Werror -O2 -fPIE -pie \
    -Wl,-e,_start -Wl,-z,max-page-size=4096 -Wl,--allow-shlib-undefined \
    -Wl,--dynamic-linker=/lib/ld-musl-aarch64.so.1 \
    work/runtime_entry.S work/hilog_sink.c \
    -Lwork/loader-test-root/lib64 -l:libc.so \
    -o work/hilog_sink
#!/bin/sh
# Build the lab libhilog replacement that prints format strings to stderr.
set -eu
cd "$(dirname "$0")/.."
clang --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -shared -fPIC \
    -fno-builtin -fno-stack-protector -Wall -Wextra -Werror -O2 \
    -Wl,-soname,libhilog.so \
    work/libhilog_trace.c \
    -Lwork/loader-test-root/lib64 -l:libc.so \
    -o work/libhilog_trace.so
#!/bin/sh
# Build the H7 dict-hilog tracing shim as a musl-linked shared object.
set -eu
cd "$(dirname "$0")/.."
clang --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -shared -fPIC \
    -fno-builtin -fno-stack-protector -Wall -Wextra -Werror -O2 \
    -Wl,-soname,libhilog_dicttrace.so \
    work/libhilog_dicttrace.c \
    -Lwork/loader-test-root/lib64 -l:libc.so \
    -o work/libhilog_dicttrace.so
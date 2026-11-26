#!/bin/sh
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
clang --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -shared -fPIC -fno-builtin -fno-stack-protector -O2 -Wl,-soname,libh7_log_formats.so work/libhilog_dicttrace.c -Lwork/composer-probe-root/lib64 -l:libc.so -o work/buffer-chain-audit-20261122/libh7_log_formats.so

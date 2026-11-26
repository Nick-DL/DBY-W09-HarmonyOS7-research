#!/bin/sh
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
clang++ --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -ffreestanding -fno-builtin -fno-stack-protector -fno-exceptions -fno-rtti -Wno-return-type-c-linkage -O2 -shared -fPIC -Wl,-soname,libh7_buffer_local_policy.so work/buffer-chain-audit-20261122/local_allocator_fast_policy.cpp work/composer-probe-root/lib64/libc.so -o work/buffer-chain-audit-20261122/libh7_buffer_fast_policy.so

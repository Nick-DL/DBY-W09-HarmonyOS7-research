#!/bin/sh
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
a=work/buffer-chain-audit-20261122
common="--target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -ffreestanding -fno-builtin -fno-stack-protector -fno-exceptions -fno-rtti -Wall -Wextra -Wno-return-type-c-linkage -O2"
clang++ $common -fPIC -shared -Wl,-soname,libh7_buffer_local_policy.so "$a/local_allocator_policy.cpp" work/composer-probe-root/lib64/libc.so -o "$a/libh7_buffer_local_policy.so"
clang++ $common -fPIE -pie -Wl,-e,_start -Wl,--dynamic-linker=/lib/ld-musl-aarch64.so.1 work/runtime_entry.S "$a/buffer_chain_launcher.cpp" work/composer-probe-root/lib64/libc.so -o "$a/buffer_chain_launcher"
sha256sum "$a/libh7_buffer_local_policy.so" "$a/buffer_chain_launcher"

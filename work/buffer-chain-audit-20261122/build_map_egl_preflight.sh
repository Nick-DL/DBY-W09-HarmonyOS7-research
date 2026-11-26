#!/bin/sh
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
a=work/buffer-chain-audit-20261122
common="--target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -ffreestanding -fno-builtin -fno-stack-protector -fno-exceptions -fno-rtti -O2 -Iwork/graphics-vdi/prototype/include -fPIE -pie -Wl,-e,_start -Wl,--dynamic-linker=/lib/ld-musl-aarch64.so.1"
for name in native_buffer_map_matrix egl_chain_probe; do
 clang++ $common work/runtime_entry.S "$a/$name.cpp" work/composer-probe-root/lib64/libc.so -o "$a/$name"
done

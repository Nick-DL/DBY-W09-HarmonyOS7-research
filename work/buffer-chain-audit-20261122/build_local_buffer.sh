#!/bin/sh
set -eu
project=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
p="$project/work/graphics-vdi/prototype"
a="$project/work/buffer-chain-audit-20261122"
out="$p/build-local-20261122"
mkdir -p "$out"
clang++ --version | head -2
common="--target=aarch64-linux-gnu -fuse-ld=lld -ffreestanding -nostdinc -nostdinc++ -nostdlib -fno-exceptions -fno-rtti -fno-stack-protector -fno-builtin -O2 -Wall -Wextra -Wno-unused-parameter -Wno-unused-function"
clang++ $common -I"$p/include" -fPIC -shared -Wl,-soname,libdisplay_buffer_vdi_impl.z.so -Wl,--allow-shlib-undefined -Wl,--no-undefined-version -Wl,-z,defs -o "$out/libdisplay_buffer_vdi_impl.z.so" "$p/src/buffer_vdi_dby.cpp" "$p/src/drm_backend.cpp" "$project/work/composer-probe-root/lib64/libc++.so"
clang++ $common -I"$p/include" -fPIE -pie -Wl,-e,_start -Wl,--dynamic-linker=/lib/ld-musl-aarch64.so.1 -Wl,--allow-shlib-undefined -o "$a/native_buffer_matrix" "$project/work/runtime_entry.S" "$a/native_buffer_matrix.cpp" "$project/work/composer-probe-root/lib64/libc.so"
sha256sum "$out/libdisplay_buffer_vdi_impl.z.so" "$a/native_buffer_matrix"

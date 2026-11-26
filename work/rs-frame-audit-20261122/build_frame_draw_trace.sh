#!/bin/sh
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
a=work/rs-frame-audit-20261122
common="--target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -ffreestanding -fno-builtin -fno-stack-protector -fno-exceptions -fno-rtti -fno-omit-frame-pointer -Wno-return-type-c-linkage -O2"
clang++ $common -fPIC -shared -Wl,-soname,libh7_frame_draw_trace.so "$a/frame_draw_trace.cpp" work/composer-probe-root/lib64/libc.so -o "$a/libh7_frame_draw_trace.so"
clang++ $common -fPIE -pie -Wl,-e,_start -Wl,--dynamic-linker=/lib/ld-musl-aarch64.so.1 work/runtime_entry.S "$a/frame_draw_launcher.cpp" work/composer-probe-root/lib64/libc.so -o "$a/frame_draw_launcher"

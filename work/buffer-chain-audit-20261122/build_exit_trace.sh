#!/bin/sh
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
a=work/buffer-chain-audit-20261122
common="--target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -ffreestanding -fno-builtin -fno-stack-protector -fno-exceptions -fno-rtti -fno-omit-frame-pointer -O2 -Wall -Wextra"
clang++ $common -shared -fPIC -Wl,-soname,libh7_exit_request_trace.so "$a/exit_request_trace.cpp" work/composer-probe-root/lib64/libc.so -o "$a/libh7_exit_request_trace.so"
clang++ $common -fPIE -pie -Wl,-e,_start -Wl,--dynamic-linker=/lib/ld-musl-aarch64.so.1 work/runtime_entry.S "$a/buffer_exittrace_launcher.cpp" work/composer-probe-root/lib64/libc.so -o "$a/buffer_exittrace_launcher"

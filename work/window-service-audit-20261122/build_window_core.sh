#!/bin/sh
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
clang++ --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -ffreestanding -fno-builtin -fno-stack-protector -fno-exceptions -fno-rtti -fno-omit-frame-pointer -O2 -fPIE -pie -Wl,-e,_start -Wl,--dynamic-linker=/lib/ld-musl-aarch64.so.1 work/runtime_entry.S work/window-service-audit-20261122/window_core_bootstrap.cpp work/composer-probe-root/lib64/libc.so -o work/window-service-audit-20261122/window_core_bootstrap

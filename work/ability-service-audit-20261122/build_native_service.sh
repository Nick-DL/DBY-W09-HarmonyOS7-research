#!/bin/sh
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
for name in native_service_launcher fault_runner native_token_query native_token_query_ipc foundation_core_bootstrap; do
 clang++ --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -ffreestanding -fno-builtin -fno-stack-protector -fno-exceptions -fno-rtti -fno-omit-frame-pointer -O2 -Wall -Wextra -fPIE -pie -Wl,-e,_start -Wl,--dynamic-linker=/lib/ld-musl-aarch64.so.1 work/runtime_entry.S "work/ability-service-audit-20261122/$name.cpp" work/composer-probe-root/lib64/libc.so -o "work/ability-service-audit-20261122/$name"
done

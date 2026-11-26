#!/bin/sh
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
a=work/rs-event-audit-20261122
common="--target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -ffreestanding -fno-builtin -fno-stack-protector -fno-exceptions -fno-rtti -fno-omit-frame-pointer -O2 -Wall -Wextra"
clang++ $common -fPIC -shared -Wl,-soname,libh7_watchdog_registration_trace.so "$a/watchdog_registration_trace.cpp" work/composer-probe-root/lib64/libc.so -o "$a/libh7_watchdog_registration_trace.so"
for name in pthread_cond_probe watchdog_launcher; do
 clang++ $common -fPIE -pie -Wl,-e,_start -Wl,--dynamic-linker=/lib/ld-musl-aarch64.so.1 work/runtime_entry.S "$a/$name.cpp" work/composer-probe-root/lib64/libc.so -o "$a/$name"
done

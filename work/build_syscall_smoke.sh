#!/bin/sh
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
clang --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -static -Wl,-e,_start work/syscall_smoke.S -o work/syscall_smoke_static
clang --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -pie -Wl,-e,_start -Wl,-z,max-page-size=4096 -Wl,--dynamic-linker=/lib/ld-musl-aarch64.so.1 work/syscall_smoke.S -o work/syscall_smoke_dynamic

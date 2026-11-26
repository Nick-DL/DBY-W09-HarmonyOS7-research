#!/bin/sh
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
clang --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -fno-builtin -fno-stack-protector -fPIE -pie -Wl,-e,_start -Wl,--dynamic-linker=/lib/ld-musl-aarch64.so.1 work/runtime_entry.S work/param_workspace_probe.c -Lwork/loader-test-root/lib64 -l:libc.so -o work/param_workspace_probe

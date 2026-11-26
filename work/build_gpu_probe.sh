#!/bin/sh
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
python3 work/prepare_gpu_probe.py
clang --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -fno-builtin -fno-stack-protector -fPIE -pie -Wl,-e,_start -Wl,-z,max-page-size=4096 -Wl,--dynamic-linker=/lib/ld-musl-aarch64.so.1 work/runtime_entry.S work/dby_gpu_probe.c -Lwork/loader-test-root/lib64 -l:libc.so -o work/dby_gpu_probe

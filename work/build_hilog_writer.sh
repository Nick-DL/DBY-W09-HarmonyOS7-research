#!/bin/sh
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
clang --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -fno-builtin -fno-stack-protector -fPIE -pie -Wl,-e,_start -Wl,-z,max-page-size=4096 -Wl,--allow-shlib-undefined -Wl,--dynamic-linker=/lib/ld-musl-aarch64.so.1 work/runtime_entry.S work/hilog_writer.c -Lwork/loader-test-root/lib64 -l:libhilog.so -l:libc.so -o work/hilog_writer

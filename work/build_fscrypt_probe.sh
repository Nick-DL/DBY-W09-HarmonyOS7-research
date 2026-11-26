#!/bin/sh
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
clang --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -static -fno-stack-protector -fno-builtin -Wl,-e,_start work/runtime_entry.S work/fscrypt_policy_probe.c -o work/fscrypt_policy_probe

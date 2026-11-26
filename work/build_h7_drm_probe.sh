#!/bin/sh
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09 || exit 1
clang --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -static -ffreestanding \
  -fno-builtin -fno-stack-protector -Wall -Wextra -Werror -O2 -Wl,-e,_start \
  work/runtime_entry.S work/h7_drm_probe.c -o work/h7_drm_probe
sha256sum work/h7_drm_probe
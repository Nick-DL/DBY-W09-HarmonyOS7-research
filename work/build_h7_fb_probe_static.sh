#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
clang++ --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -static \
    -fno-builtin -fno-stack-protector -fno-exceptions -fno-rtti -ffreestanding \
    -Wall -Wextra -O2 -Wl,-e,_start \
    work/runtime_entry.S work/h7_fb_probe.cpp -o work/h7_fb_probe_static
sha256sum work/h7_fb_probe_static
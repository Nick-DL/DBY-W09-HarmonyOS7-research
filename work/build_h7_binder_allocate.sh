#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
clang++ --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -static \
    -ffreestanding -fno-builtin -fno-exceptions -fno-rtti -fno-stack-protector \
    -O2 -Wl,-e,_start -Iwork/graphics-vdi/prototype/include \
    work/runtime_entry.S work/h7_binder_allocate.cpp -o work/h7_binder_allocate

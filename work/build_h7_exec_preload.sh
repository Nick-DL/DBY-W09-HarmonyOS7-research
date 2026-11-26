#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
clang --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -static \
    -ffreestanding -fno-builtin -fno-stack-protector -Wall -Wextra -Werror \
    -O2 -Wl,-e,_start \
    work/runtime_entry.S work/h7_exec_preload.c \
    -o work/h7_exec_preload
#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
clang++ --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -static \
    -ffreestanding -fno-builtin -fno-exceptions -fno-rtti -fno-stack-protector \
    -O2 -Wl,-e,_start -Iwork/graphics-vdi/prototype/include \
    -DH7_RENDER_TOKEN="${H7_RENDER_TOKEN:-671783669}" \
    work/runtime_entry.S work/h7_render_token_launcher.cpp \
    -o "${H7_RENDER_TOKEN_OUTPUT:-work/h7_render_token_launcher}"

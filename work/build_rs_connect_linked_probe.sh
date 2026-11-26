#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
clang++ --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib \
    -fno-builtin -fno-stack-protector -Wall -Wextra -Werror -O2 -fPIE -pie \
    -Wl,-e,_start -Wl,-z,max-page-size=4096 -Wl,--allow-shlib-undefined \
    -Wl,-rpath,/animation-probe \
    -Wl,--dynamic-linker=/lib/ld-musl-aarch64.so.1 \
    work/runtime_entry.S work/rs_connect_to_render_linked_probe.cpp \
    -Lwork/loader-test-root/lib64 -l:libc.so \
    -Lwork/bootanimation-donor -l:librender_service_client.z.so \
    -o work/rs_connect_to_render_linked_probe

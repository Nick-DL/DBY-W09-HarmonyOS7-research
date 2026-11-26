#!/bin/sh
# Build the frame-trace stub library used by the H7 frame probe.
set -eu
cd "$(dirname "$0")/.."
clang --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -shared -fPIC \
    -fno-builtin -fno-stack-protector -Wall -Wextra -Werror -O2 \
    -Wl,-soname,libframe_stub.so \
    work/libframe_stub.c \
    -o work/libframe_stub.so
clang++ --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib \
    -fno-builtin -fno-stack-protector -Wall -Wextra -Werror -O2 -fPIE -pie \
    -Wl,-e,_start -Wl,-z,max-page-size=4096 -Wl,--allow-shlib-undefined \
    -Wl,-rpath,/animation-probe \
    -Wl,--dynamic-linker=/lib/ld-musl-aarch64.so.1 \
    work/runtime_entry.S work/h7_rs_frame_probe.cpp \
    -Lwork/loader-test-root/lib64 -l:libc.so \
    -Lwork/bootanimation-donor -l:librender_service_client.z.so \
    -Lwork/composer-probe-root/lib64 -l:librender_service_base.z.so \
    -Lwork/composer-probe-root/lib64 -l:libsurface.z.so \
    -Lwork -l:libframe_stub.so \
    -o work/h7_rs_frame_probe
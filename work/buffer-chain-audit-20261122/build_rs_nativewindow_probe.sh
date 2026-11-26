#!/bin/sh
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
clang++ --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -fno-builtin -fno-stack-protector -Wall -Wextra -Werror -Wno-unused-function -Iwork/graphics-vdi/prototype/include -O2 -fPIE -pie -Wl,-e,_start -Wl,-z,max-page-size=4096 -Wl,--allow-shlib-undefined -Wl,-rpath,/animation-probe -Wl,--dynamic-linker=/lib/ld-musl-aarch64.so.1 work/runtime_entry.S work/buffer-chain-audit-20261122/rs_nativewindow_probe.cpp -Lwork/loader-test-root/lib64 -l:libc.so -Lwork/bootanimation-donor -l:librender_service_client.z.so -Lwork/composer-probe-root/lib64 -l:librender_service_base.z.so -l:libsurface.z.so -Lwork -l:libframe_stub.so -o work/buffer-chain-audit-20261122/rs_nativewindow_probe
sha256sum work/buffer-chain-audit-20261122/rs_nativewindow_probe

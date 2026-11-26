#!/bin/sh
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
p=work/graphics-vdi/prototype
python3 "$p/tools/gen_composer_abi.py"
mkdir -p "$p/build-layer-abi-20261122"
clang++ --target=aarch64-linux-gnu -fuse-ld=lld -ffreestanding -nostdinc -nostdlib -nostdinc++ -fno-exceptions -fno-rtti -fno-stack-protector -fno-builtin -O2 -Wall -Wextra -Wno-unused-parameter -Wno-unused-function -DDBY_TRACE -DDBY_SOFTWARE_VSYNC -DDBY_NO_PANEL_COMMIT -I$p/include -fPIC -shared -Wl,-soname,libdisplay_composer_vdi_impl.z.so -Wl,--allow-shlib-undefined -Wl,--no-undefined-version -Wl,-z,defs -o "$p/build-layer-abi-20261122/libdisplay_composer_vdi_impl.z.so" "$p/src/composer_dby.cpp" "$p/src/drm_backend.cpp" work/composer-probe-root/lib64/libc++.so work/composer-probe-root/lib64/libc.so
sha256sum "$p/build-layer-abi-20261122/libdisplay_composer_vdi_impl.z.so"

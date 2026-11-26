#!/bin/sh
# Compile feasibility only: generated signing key is NOT compatible with OEM-signed modules.
set -eu
root=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
src=/var/tmp/matepad11-kernel4-reference
out=/var/tmp/matepad11-kernel4-compilecheck
mkdir -p "$out"
if [ ! -f "$out/.config" ]; then
 cp /var/tmp/matepad11-kernel4-build/.config "$out/.config"
 "$src/scripts/config" --file "$out/.config" --set-str MODULE_SIG_KEY certs/signing_key.pem
fi
make -C "$src" O="$out" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- CC="clang --target=aarch64-linux-gnu" CLANG_TRIPLE=aarch64-linux-gnu- LD=aarch64-linux-gnu-ld AR=llvm-ar NM=llvm-nm OBJCOPY=llvm-objcopy OBJDUMP=llvm-objdump STRIP=llvm-strip HOSTCC=clang olddefconfig
make -C "$src" O="$out" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- CC="clang --target=aarch64-linux-gnu" CLANG_TRIPLE=aarch64-linux-gnu- LD=aarch64-linux-gnu-ld AR=llvm-ar NM=llvm-nm OBJCOPY=llvm-objcopy OBJDUMP=llvm-objdump STRIP=llvm-strip HOSTCC=clang WLAN_COMMON_INC="$src/drivers/qca-wifi-host-cmn" WLAN_FW_API="$src/fw-api" KCFLAGS="-Wno-error=default-const-init-field-unsafe -Wno-error=implicit-enum-enum-cast" -j6 Image.gz

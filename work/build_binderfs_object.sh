#!/bin/sh
set -eu
root=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
src=/var/tmp/matepad11-kernel4-reference
out=/var/tmp/matepad11-kernel4-build
if patch --dry-run -p1 -d "$src" -i "$root/work/kernel-patches/0001-binderfs-control-refcount.patch" >/dev/null 2>&1; then
 patch -p1 -d "$src" -i "$root/work/kernel-patches/0001-binderfs-control-refcount.patch"
fi
make -C "$src" O="$out" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- CC="clang --target=aarch64-linux-gnu" CLANG_TRIPLE=aarch64-linux-gnu- LD=ld.lld AR=llvm-ar NM=llvm-nm OBJCOPY=llvm-objcopy OBJDUMP=llvm-objdump STRIP=llvm-strip HOSTCC=clang olddefconfig
make -C "$src" O="$out" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- CC="clang --target=aarch64-linux-gnu" CLANG_TRIPLE=aarch64-linux-gnu- LD=ld.lld AR=llvm-ar NM=llvm-nm OBJCOPY=llvm-objcopy OBJDUMP=llvm-objdump STRIP=llvm-strip HOSTCC=clang -j4 "${1:-drivers/android/binderfs.o}"

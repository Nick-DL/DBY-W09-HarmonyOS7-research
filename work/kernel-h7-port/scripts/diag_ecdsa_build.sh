#!/bin/bash
# Diagnose why crypto/ecdsa_generic.o has no build rule.
set -u
W=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/kernel-h7-port
SRC=/var/tmp/matepad11-kernel4-h7src
OUT=/var/tmp/matepad11-kernel4-h7build
echo '=== config symbols ==='
grep -E '^CONFIG_(CRYPTO_ECDSA|CRYPTO_ECC|CRYPTO_ECDH|CRYPTO_AKCIPHER|ASN1)' "$OUT/.config"
echo '=== crypto/Kconfig patch area ==='
grep -n -A12 'config CRYPTO_ECC' "$SRC/crypto/Kconfig" | head -20
echo '=== crypto/Makefile tail ==='
tail -8 "$SRC/crypto/Makefile"
echo '=== try subdir make of ecdsa objects ==='
make -C "$SRC" O="$OUT" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
  CC="clang --target=aarch64-linux-gnu" CLANG_TRIPLE=aarch64-linux-gnu- \
  LD=aarch64-linux-gnu-ld AR=llvm-ar NM=llvm-nm OBJCOPY=llvm-objcopy \
  OBJDUMP=llvm-objdump STRIP=llvm-strip HOSTCC=clang \
  KCFLAGS="-Wno-error=default-const-init-field-unsafe -Wno-error=implicit-enum-enum-cast" \
  -j4 crypto/ecdsa.o 2>&1 | tail -15
echo '=== make the whole crypto dir (limited) ==='
make -C "$SRC" O="$OUT" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
  CC="clang --target=aarch64-linux-gnu" CLANG_TRIPLE=aarch64-linux-gnu- \
  LD=aarch64-linux-gnu-ld AR=llvm-ar NM=llvm-nm OBJCOPY=llvm-objcopy \
  OBJDUMP=llvm-objdump STRIP=llvm-strip HOSTCC=clang \
  KCFLAGS="-Wno-error=default-const-init-field-unsafe -Wno-error=implicit-enum-enum-cast" \
  crypto/ 2>&1 | tail -25

#!/bin/bash
# Fast compile check of only the ported objects before committing to a full
# 20-40 minute kernel build.
set -u
W=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/kernel-h7-port
SRC=/var/tmp/matepad11-kernel4-h7src
OUT=/var/tmp/matepad11-kernel4-h7build
CFG=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/kernel.config
LOG="$W/logs/kernel-h7-objectcheck.log"
mkdir -p "$OUT"
cd "$SRC" || exit 2
MAKE_ARGS=(ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-
  CC="clang --target=aarch64-linux-gnu" CLANG_TRIPLE=aarch64-linux-gnu-
  LD=aarch64-linux-gnu-ld AR=llvm-ar NM=llvm-nm OBJCOPY=llvm-objcopy
  OBJDUMP=llvm-objdump STRIP=llvm-strip HOSTCC=clang
  WLAN_COMMON_INC="$SRC/drivers/qca-wifi-host-cmn" WLAN_FW_API="$SRC/fw-api")
if [ ! -f "$OUT/.config" ]; then
  cp "$CFG" "$OUT/.config"
  "$SRC/scripts/config" --file "$OUT/.config" \
    --set-str MODULE_SIG_KEY certs/signing_key.pem \
    --set-str SYSTEM_TRUSTED_KEYS "" \
    --disable MODULE_SIG_FORCE \
    --enable BINDER_SENDER_INFO \
    --enable CRYPTO_ECDSA
fi
{
  echo "=== object check $(date -u +%FT%TZ) ==="
  make -C "$SRC" O="$OUT" "${MAKE_ARGS[@]}" olddefconfig
  grep -E '^CONFIG_(BINDER_SENDER_INFO|CRYPTO_ECDSA|CRYPTO_ECC|FS_VERITY|ACCESS_TOKENID)=' "$OUT/.config"
  make -C "$SRC" O="$OUT" "${MAKE_ARGS[@]}" \
    KCFLAGS="-Wno-error=default-const-init-field-unsafe -Wno-error=implicit-enum-enum-cast" \
    -j10 prepare
  make -C "$SRC" O="$OUT" "${MAKE_ARGS[@]}" \
    KCFLAGS="-Wno-error=default-const-init-field-unsafe -Wno-error=implicit-enum-enum-cast" \
    -j10 \
    drivers/android/binder.o \
    fs/proc/h7_dsmm.o \
    fs/verity/ \
    crypto/ \
    drivers/gpu/drm/drm_ioctl.o \
    techpack/display/msm/msm_gem.o \
    fs/ext4/ioctl.o
  rc=$?
  echo "OBJECT_CHECK_EXIT_CODE=$rc"
  echo "OBJECT_CHECK_EXIT_CODE=$rc" > "$W/logs/objectcheck-exit.txt"
  exit $rc
} 2>&1 | tee "$LOG"


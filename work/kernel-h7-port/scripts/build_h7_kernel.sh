#!/bin/bash
# Reproducible DBY-W09 4.19.157 kernel build with HarmonyOS interface patches.
#
# Config base: outputs/baseline-20261107/kernel.config, i.e. the running
# HarmonyOS 4.3 device's /proc/config.gz. Deviations are limited to what the
# build needs and are recorded by config_diff step below:
#  - MODULE_SIG_KEY: huawei_signing_key.pem (not distributed) -> generated key
#  - MODULE_SIG_FORCE: disabled for first bring-up so OEM-signed vendor modules
#    may load after the module CRC check; this does NOT make signatures valid
#    and the resulting image must not be treated as production.
#  - BINDER_SENDER_INFO, CRYPTO_ECDSA: enable the newly ported interfaces.
set -u
W=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/kernel-h7-port
SRC=/var/tmp/matepad11-kernel4-h7src
OUT=/var/tmp/matepad11-kernel4-h7build
CFG=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/kernel.config
LOG="$W/logs/kernel-h7-build.log"
mkdir -p "$W/logs" "$OUT"
cd "$SRC" || exit 2

MAKE_ARGS=(ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-
  CC="clang --target=aarch64-linux-gnu" CLANG_TRIPLE=aarch64-linux-gnu-
  LD=aarch64-linux-gnu-ld AR=llvm-ar NM=llvm-nm OBJCOPY=llvm-objcopy
  OBJDUMP=llvm-objdump STRIP=llvm-strip HOSTCC=clang
  WLAN_COMMON_INC="$SRC/drivers/qca-wifi-host-cmn" WLAN_FW_API="$SRC/fw-api")

record() { echo "=== $* ===" ; }

{
record "build start: $(date -u +%FT%TZ)"
record "source tree: $SRC"
record "toolchain: $(clang --version | head -1) / $(aarch64-linux-gnu-ld --version | head -1)"
} | tee "$LOG"

if [ ! -f "$OUT/.config" ]; then
  cp "$CFG" "$OUT/.config"
fi
# Config overrides are applied every run (idempotent).
#  - LOCALVERSION "-perf+" reproduces the running kernel's version string,
#    which is also the vermagic of the OEM-signed vendor modules
#    ("4.19.157-perf+ SMP preempt mod_unload modversions aarch64").
#  - ANDROID_BINDERFS is disabled for the HarmonyOS userspace image: donor
#    ueventd.config expects legacy /dev/binder,hwbinder,vndbinder misc devices
#    and H7 init has no binderfs mount in its startup path. This mirrors the
#    SM-G986N H6 bring-up (its kernel had to be rebuilt with binderfs off
#    before /dev/binder appeared). Android-side binderfs isolation is not
#    needed on this image.
"$SRC/scripts/config" --file "$OUT/.config" \
  --set-str MODULE_SIG_KEY certs/signing_key.pem \
  --set-str SYSTEM_TRUSTED_KEYS "" \
  --disable MODULE_SIG_FORCE \
  --enable BINDER_SENDER_INFO \
  --enable CRYPTO_ECDSA \
  --set-str LOCALVERSION "-perf+" \
  --disable ANDROID_BINDERFS

make -C "$SRC" O="$OUT" "${MAKE_ARGS[@]}" olddefconfig >> "$LOG" 2>&1
rc=$?
if [ $rc -ne 0 ]; then echo "olddefconfig failed rc=$rc" | tee -a "$LOG"; echo "BUILD_EXIT_CODE=$rc" > "$W/logs/build-exit.txt"; exit $rc; fi

grep -E '^CONFIG_(BINDER_SENDER_INFO|CRYPTO_ECDSA|CRYPTO_ECC|FS_VERITY|FS_VERITY_BUILTIN_SIGNATURES|ACCESS_TOKENID|ANDROID_BINDERFS|EROFS_FS_HUAWEI_EXTENSION|PID_NS|USER_NS|DEVTMPFS|LOCALVERSION)=' "$OUT/.config" | sort | tee -a "$LOG"
grep -E '^# CONFIG_DEVTMPFS|^CONFIG_MODULE_SIG' "$OUT/.config" | sort | tee -a "$LOG"

make -C "$SRC" O="$OUT" "${MAKE_ARGS[@]}" \
  KCFLAGS="-Wno-error=default-const-init-field-unsafe -Wno-error=implicit-enum-enum-cast" \
  -j10 Image.gz >> "$LOG" 2>&1
rc=$?
echo "BUILD_EXIT_CODE=$rc" > "$W/logs/build-exit.txt"
echo "=== build finished: $(date -u +%FT%TZ) exit=$rc ===" | tee -a "$LOG"
exit $rc

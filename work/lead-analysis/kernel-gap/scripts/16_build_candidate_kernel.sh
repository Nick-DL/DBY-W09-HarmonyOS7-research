#!/bin/bash
# task-10 offline verification: build the "minimal desktop kernel" candidate.
#
# Contents (relative to the stock DBY 4.19.157 device config):
#   + BINDER_SENDER_INFO=y          (patch 0001: BINDER_GET_SENDER_INFO b/32)
#   + DRM master UID relax          (patch 0002)
#   + msm_gem new-page flush        (patch 0003)
#   + proc/dsmm                     (patch 0004, low risk / needed by H7 init param load)
#   + code-sign/ECDSA               (patch 0005, harmless carry-over from earlier port)
#   + CGROUP_PIDS=y, CGROUP_DEVICE=y (new, for H7 /dev/pids + sandbox)
#   keep ANDROID_BINDERFS=y         (current recovery preinit depends on it!)
#   keep MODULE_SIG_FORCE=n, LOCALVERSION="-perf+" (same as previous h7-port builds)
#
# Uses an O= tree copied from /var/tmp/matepad11-kernel4-h7build so the build is
# incremental (objects are valid for the same patched source tree).
# No device interaction. Output: /var/tmp/matepad11-kernel4-kgapbuild/Image.gz
set -u
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
W=$ROOT/work/lead-analysis/kernel-gap
SRC=/var/tmp/matepad11-kernel4-h7src
OUT=/var/tmp/matepad11-kernel4-kgapbuild
CFG=$ROOT/outputs/baseline-20261107/kernel.config
LOG=$W/data/candidate-kernel-build.log
mkdir -p "$W/data"
cd "$SRC" || exit 2

MAKE_ARGS=(ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-
  CC="clang --target=aarch64-linux-gnu" CLANG_TRIPLE=aarch64-linux-gnu-
  LD=aarch64-linux-gnu-ld AR=llvm-ar NM=llvm-nm OBJCOPY=llvm-objcopy
  OBJDUMP=llvm-objdump STRIP=llvm-strip HOSTCC=clang
  WLAN_COMMON_INC="$SRC/drivers/qca-wifi-host-cmn" WLAN_FW_API="$SRC/fw-api")

{
echo "=== task-10 minimal desktop kernel candidate build $(date -u +%FT%TZ) ==="
echo "source: $SRC"
echo "out: $OUT"
if [ ! -f "$OUT/.config" ]; then
  echo "--- seed O= tree from h7build (incremental objects) ---"
  rm -rf "$OUT"
  cp -a /var/tmp/matepad11-kernel4-h7build "$OUT"
fi
cp "$CFG" "$OUT/.config"
"$SRC/scripts/config" --file "$OUT/.config" \
  --set-str MODULE_SIG_KEY certs/signing_key.pem \
  --set-str SYSTEM_TRUSTED_KEYS "" \
  --disable MODULE_SIG_FORCE \
  --enable BINDER_SENDER_INFO \
  --enable CRYPTO_ECDSA \
  --enable ANDROID_BINDERFS \
  --enable CGROUP_PIDS \
  --enable CGROUP_DEVICE \
  --set-str LOCALVERSION "-perf+"
make -C "$SRC" O="$OUT" "${MAKE_ARGS[@]}" olddefconfig
echo '--- effective config ---'
grep -E '^CONFIG_(BINDER_SENDER_INFO|ANDROID_BINDERFS|CGROUP_PIDS|CGROUP_DEVICE|MODULE_SIG_FORCE|LOCALVERSION|ACCESS_TOKENID|PSI|HW_F2FS_FS|DRM|QCOM_KGSL|ION|DMA_SHARED_BUFFER|FS_VERITY|EROFS_FS)=' "$OUT/.config" | sort
make -C "$SRC" O="$OUT" "${MAKE_ARGS[@]}" \
  KCFLAGS="-Wno-error=default-const-init-field-unsafe -Wno-error=implicit-enum-enum-cast" \
  -j10 Image.gz
rc=$?
echo "CANDIDATE_BUILD_EXIT_CODE=$rc"
echo "CANDIDATE_BUILD_EXIT_CODE=$rc" > "$W/data/candidate-build-exit.txt"
if [ $rc -eq 0 ]; then
  ls -la "$OUT/arch/arm64/boot/Image.gz" "$OUT/System.map"
  sha256sum "$OUT/arch/arm64/boot/Image.gz" "$OUT/System.map" | tee "$W/data/candidate-kernel-hashes.txt"
  cat "$OUT/include/generated/utsrelease.h"
  grep -cE 'BINDER_GET_SENDER_INFO|binder_sender_info' "$OUT/.config" || true
  for sym in fsverity_ioctl_enable_code_sign fsverity_enable_with_descriptor proc_dsmm_init \
             msm_gem_flush_new_pages drm_setmaster_ioctl binder_devices_param; do
    echo "symbol $sym: $(grep -c " $sym$" "$OUT/System.map" 2>/dev/null || echo 0)"
  done
  grep -E ' pids_css_alloc$| cgroup_pids|devcgroup|binder_sender' "$OUT/System.map" | head -10
fi
echo "=== build finished $(date -u +%FT%TZ) exit=$rc ==="
} 2>&1 | tee "$LOG"
exit ${rc:-1}

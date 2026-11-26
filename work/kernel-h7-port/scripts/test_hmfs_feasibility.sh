#!/bin/bash
# Corrected CONFIG_HMFS_FS compile-feasibility test on DBY 4.19.157.
# Requires the fs/hmfs Kconfig+Makefile wiring (patch 0006) and enables the
# in-tree MAS block dependency chain. Uses a separate O= dir; does not touch the
# main Image.gz build config.
set -u
W=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/kernel-h7-port
SRC=/var/tmp/matepad11-kernel4-h7src
OUT=/var/tmp/matepad11-kernel4-h7hmfs
BASE=/var/tmp/matepad11-kernel4-h7build/.config
mkdir -p "$OUT"
LOG="$W/logs/hmfs-feasibility.log"
MAKE_ARGS=(ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-
  CC="clang --target=aarch64-linux-gnu" CLANG_TRIPLE=aarch64-linux-gnu-
  LD=aarch64-linux-gnu-ld AR=llvm-ar NM=llvm-nm OBJCOPY=llvm-objcopy
  OBJDUMP=llvm-objdump STRIP=llvm-strip HOSTCC=clang
  WLAN_COMMON_INC="$SRC/drivers/qca-wifi-host-cmn" WLAN_FW_API="$SRC/fw-api")
{
echo "=== HMFS feasibility (corrected) $(date -u +%FT%TZ) ==="
echo '--- fs/Makefile + fs/Kconfig wiring ---'
grep -n 'hmfs' "$SRC/fs/Makefile" "$SRC/fs/Kconfig"
echo '--- config: enable MAS block chain + HMFS ---'
rm -f "$OUT/.config"
cp "$BASE" "$OUT/.config"
"$SRC/scripts/config" --file "$OUT/.config" \
  --enable MAS_BLK \
  --enable MAS_UNISTORE_PRESERVE \
  --enable HMFS_FS \
  --enable HMFS_FS_XATTR \
  --enable HMFS_FS_SECURITY
make -C "$SRC" O="$OUT" "${MAKE_ARGS[@]}" olddefconfig
grep -E '^CONFIG_(HMFS|MAS_)' "$OUT/.config" | head -20
echo '--- build fs/hmfs + MAS block objects (normal Werror settings) ---'
make -C "$SRC" O="$OUT" "${MAKE_ARGS[@]}" \
  KCFLAGS="-Wno-error=default-const-init-field-unsafe -Wno-error=implicit-enum-enum-cast" \
  -j8 fs/hmfs/ block/mas_blk_unistore.o block/mas_blk_unistore_register.o
rc=$?
echo "HMFS_BUILD_EXIT_CODE=$rc"
echo "HMFS_BUILD_EXIT_CODE=$rc" > "$W/logs/hmfs-exit.txt"
echo '--- built objects ---'
find "$OUT/fs/hmfs" -name '*.o' | wc -l
find "$OUT/fs/hmfs" -name '*.o' | head -30
} 2>&1 | tee "$LOG"

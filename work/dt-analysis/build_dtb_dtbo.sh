#!/bin/bash
# Build DBY-W09 device trees (kona SoC base DTB + DBY DTBO overlays) from the yunsmall
# dby-w09-4.0 reference tree (commit eb8c37cfb11fbcd220c285dc0b62ac9affff0e23).
#
#   * new out-of-tree build dir /var/tmp/matepad11-dt-build (the existing
#     /var/tmp/matepad11-kernel4-compilecheck dir is only read for its .config)
#   * base DTBs: kernel scripts/dtc (DTC 1.4.6) -- reproduces the shipped boot.img DTBs byte-for-byte
#   * overlays:  system dtc >= 1.7 (Android dtbo toolchain semantics) -- reproduces the shipped
#     dtbo.img entries; kernel dtc 1.4.6 is kept as control (it emits 76 extra root-target
#     fragments and does not match the shipped entries)
#   * the source tree is NOT modified
#
# Usage: bash build_dtb_dtbo.sh [--reconfigure]
set -eu
K=${K:-/var/tmp/matepad11-kernel4-reference}
OUT=${OUT:-/var/tmp/matepad11-dt-build}
PROJ=${PROJ:-/mnt/d/MatePad11/HarmonyOS7-DBY-W09}
ART=$PROJ/outputs/dt-analysis/artifacts
LOG=$PROJ/outputs/dt-analysis/build-logs
mkdir -p "$OUT" "$ART" "$LOG"
REF_CONFIG=${REF_CONFIG:-/var/tmp/matepad11-kernel4-compilecheck/.config}

Q=$K/arch/arm64/boot/dts/vendor/qcom
DTSROOT=$K/arch/arm64/boot/dts
CPP="clang -E -x assembler-with-cpp"
CPPFLAGS="-nostdinc -undef -D__DTS__ -I$K/scripts/dtc/include-prefixes -I$Q -I$DTSROOT -I$K/include -I$K/arch/arm64/include"

echo "=== toolchain/env ==="
clang --version | head -1

if [ "${1:-}" = "--reconfigure" ] || [ ! -f "$OUT/.config" ]; then
  echo "=== copy reference config from compilecheck (read-only) ==="
  cp "$REF_CONFIG" "$OUT/.config"
fi

echo "=== olddefconfig + in-tree host dtc ==="
MAKEFLAGS_COMMON=(ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-
  CC=clang CLANG_TRIPLE=aarch64-linux-gnu-
  LD=aarch64-linux-gnu-ld AR=llvm-ar NM=llvm-nm OBJCOPY=llvm-objcopy
  OBJDUMP=llvm-objdump STRIP=llvm-strip HOSTCC=clang)
make -C "$K" O="$OUT" "${MAKEFLAGS_COMMON[@]}" olddefconfig >>"$LOG/olddefconfig.log" 2>&1 || {
  tail -20 "$LOG/olddefconfig.log"; exit 1; }
make -C "$K" O="$OUT" "${MAKEFLAGS_COMMON[@]}" scripts_dtc >>"$LOG/scripts_dtc.log" 2>&1 || {
  tail -30 "$LOG/scripts_dtc.log"; exit 1; }
KDTC=$OUT/scripts/dtc/dtc
SYSDTC=${SYSDTC:-$(command -v dtc)}
[ -x "$KDTC" ] || { echo "no kernel dtc at $KDTC"; exit 1; }
[ -n "$SYSDTC" ] || { echo "no system dtc"; exit 1; }
echo "kernel dtc: $($KDTC --version)"
echo "system dtc: $($SYSDTC --version)"

compile_dts() { # $1=source .dts  $2=out name (dir: $3)  $4=dtc binary  $5=extra dtc args
  local src=$1 name=$2 dir=${3:-$OUT/dtb} dtc=$4 extra=${5:-}
  local pre=$OUT/pre/$name.pre.tmp
  local dtb=$dir/$name
  mkdir -p "$(dirname "$pre")" "$dir"
  # shellcheck disable=SC2086
  $CPP $CPPFLAGS -o "$pre" "$src" 2>"$OUT/pre/$name.cpp.err" || {
    echo "CPP FAILED: $src"; tail -20 "$OUT/pre/$name.cpp.err"; return 1; }
  # shellcheck disable=SC2086
  $dtc -I dts -O dtb -b 0 $extra -i "$(dirname "$src")" -i "$DTSROOT" \
       -i "$K/scripts/dtc/include-prefixes" -o "$dtb" "$pre" \
       2>"$OUT/pre/$name.dtc.err" || {
    echo "DTC FAILED: $src"; tail -20 "$OUT/pre/$name.dtc.err"; return 1; }
  echo "  built $name ($(stat -c%s "$dtb") bytes)"
}

echo "=== [1] kona SoC base DTBs (kernel dtc 1.4.6, matches shipped boot.img DTBs) ==="
for f in kona.dts kona-v2.dts kona-v2.1.dts; do
  compile_dts "$Q/$f" "$(basename "$f" .dts).dtb" "$OUT/dtb" "$KDTC" "-@"
done

echo "=== [2] DBY-W09 overlays (system dtc, matches shipped dtbo.img entry semantics) ==="
for d in "$Q"/kona/DBY/W09_V*; do
  v=$(basename "$d")
  compile_dts "$d/overlay.dts" "DBY_${v}_overlay.dtbo" "$OUT/dtb" "$SYSDTC" "-@"
done

echo "=== [3] control builds with kernel dtc 1.4.6 (documented difference) ==="
mkdir -p "$OUT/dtb-kernel-dtc"
for f in kona.dts kona-v2.dts kona-v2.1.dts; do
  compile_dts "$Q/$f" "$(basename "$f" .dts).dtb" "$OUT/dtb-kernel-dtc" "$KDTC" "-@"
done
for d in "$Q"/kona/DBY/W09_V*; do
  v=$(basename "$d")
  compile_dts "$d/overlay.dts" "DBY_${v}_overlay.dtbo" "$OUT/dtb-kernel-dtc" "$KDTC" "-@"
done

echo "=== [4] artifacts + sha256 ==="
rm -rf "$ART"
mkdir -p "$ART"
cp -f "$OUT"/dtb/*.dtb "$OUT"/dtb/*.dtbo "$ART"/
( cd "$ART" && sha256sum *.dtb *.dtbo > SHA256SUMS.txt && cat SHA256SUMS.txt )
echo "=== done: $OUT/dtb (primary), $OUT/dtb-kernel-dtc (control), artifacts in $ART ==="

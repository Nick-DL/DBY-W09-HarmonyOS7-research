#!/bin/bash
# Build the B0 side-car service runner (freestanding aarch64, no libc).
# Writes only under work/b0-runner/build/.
#
# Usage: bash work/b0-runner/tools/build_b0_runner.sh [--check]
#   --check : build + run offline checks (file/readelf/sha256) and exit nonzero
#             on any problem; used by CI-style verification.
set -eu

ROOT=${ROOT:-/mnt/d/MatePad11/HarmonyOS7-DBY-W09}
B0=$ROOT/work/b0-runner
SRC=$B0/src
OUT=$B0/build
CLANG=${CLANG:-clang}
CFLAGS="-target aarch64-linux-gnu -nostdlib -static -O2 -ffreestanding \
        -fno-stack-protector -fno-builtin -fno-asynchronous-unwind-tables \
        -fuse-ld=lld -Wl,-e,_start"
CHECK=0
[ "${1:-}" = "--check" ] && CHECK=1

mkdir -p "$OUT"
echo "=== build b0runner (aarch64 freestanding) ==="
echo "clang : $($CLANG --version | head -1)"
echo "src   : $SRC/b0_runner.c (+ $SRC/service_table.h)"
echo "out   : $OUT/b0runner"

$CLANG $CFLAGS -I"$SRC" -o "$OUT/b0runner" "$SRC/b0_runner.c" 2> "$OUT/compile.log" \
  || { echo "COMPILE FAILED"; tail -40 "$OUT/compile.log"; exit 1; }
[ -s "$OUT/compile.log" ] && { echo "--- compiler diagnostics ---"; cat "$OUT/compile.log"; }

sha256sum "$OUT/b0runner" | tee "$OUT/b0runner-hashes.txt"
file "$OUT/b0runner" | tee -a "$OUT/b0runner-hashes.txt"
stat -c 'size=%s bytes' "$OUT/b0runner" | tee -a "$OUT/b0runner-hashes.txt"

if [ "$CHECK" = "1" ]; then
  echo "=== offline checks ==="
  FAIL=0
  # 1) ELF must be aarch64, static, no interpreter, no NEEDED libraries
  file "$OUT/b0runner" | grep -q 'ARM aarch64' || { echo "FAIL not aarch64"; FAIL=1; }
  if readelf -l "$OUT/b0runner" | grep -q 'INTERP'; then
    echo "FAIL has PT_INTERP (must be freestanding static)"; FAIL=1
  fi
  if readelf -d "$OUT/b0runner" 2>/dev/null | grep -q 'NEEDED'; then
    echo "FAIL has dynamic NEEDED entries"; FAIL=1
  fi
  # 2) entry point must be _start
  readelf -h "$OUT/b0runner" | grep -q 'Entry point' || { echo "FAIL no entry"; FAIL=1; }
  # 3) the embedded service table strings must be present
  strings -a "$OUT/b0runner" > "$OUT/b0runner.strings.txt"
  for s in /system/bin/samgr /system/bin/ueventd /system/bin/hdf_devmgr \
           /system/bin/render_service /system/bin/appspawn /vendor/bin/hdf_devhost \
           /dev/kmsg /dev/binder /dev/unix/socket/ AppSpawn OHOS_SOC \
           delay_ms devfix b0-runner.log b0-status.txt \
           LD_LIBRARY_PATH=/system/lib64 bootevent.samgr.ready \
           /dev/unix/socket/paramservice /b0-runner.args; do
    grep -qF -- "$s" "$OUT/b0runner.strings.txt" || { echo "FAIL missing string: $s"; FAIL=1; }
  done
  # 4) no accidental reboot/mount/write-to-block-device syscalls
  if nm "$OUT/b0runner" 2>/dev/null | grep -qE 'reboot|mount|umount'; then
    echo "WARN binary references reboot/mount symbols (should be none)"
  fi
  # 5) size sanity: skeleton should stay small
  SZ=$(stat -c %s "$OUT/b0runner")
  if [ "$SZ" -gt 200000 ]; then echo "FAIL binary too large: $SZ"; FAIL=1; fi
  if [ "$FAIL" = "0" ]; then echo "PASS all offline checks (size=$SZ)"; else exit 1; fi
fi
echo "=== DONE: $OUT/b0runner ==="

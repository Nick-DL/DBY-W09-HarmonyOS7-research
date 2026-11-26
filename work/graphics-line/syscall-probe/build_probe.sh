#!/bin/bash
# build_probe.sh — build the freestanding LD_PRELOAD syscall probe for H7 render_service.
#
# Host: WSL Ubuntu (clang 21 + lld). Cross target: aarch64-linux-gnu, no sysroot needed
# because the probe is freestanding (own typedefs + raw syscalls, no libc).
#
# Output: librtrace.so   (aarch64 shared object, no DT_NEEDED, no undefined symbols)
#         render_launcher (optional fallback static executable, see render_launcher.c)
set -u
cd "$(dirname "$0")"

CLANG=${CLANG:-clang}
LLD=${LLD:-ld.lld}
OUT=${OUT:-librtrace.so}

echo "== toolchain =="
"$CLANG" --version | head -2
echo

echo "== syscall number sanity check (against DBY 4.19 kernel headers, if present) =="
KREF=/var/tmp/matepad11-kernel4-reference
UNISTD="$KREF/include/uapi/asm-generic/unistd.h"
if [ -f "$UNISTD" ]; then
    for name in ioctl openat close read write newfstatat fsync clock_gettime getpid gettid prctl mmap mprotect statx faccessat faccessat2 dup dup3; do
        n=$(grep -E "^#define __NR_${name}[[:space:]]" "$UNISTD" | head -1 | awk '{print $3}')
        echo "  __NR_${name} = ${n:-(not found)}"
    done
else
    echo "  (kernel headers not found at $UNISTD, skipping)"
fi
echo

echo "== compile $OUT =="
"$CLANG" --target=aarch64-linux-gnu -O2 -fPIC -shared -nostdlib \
    -fuse-ld=lld \
    -fno-builtin -fno-stack-protector -fno-asynchronous-unwind-tables -fno-unwind-tables \
    -fvisibility=hidden -Wl,-z,defs -Wl,-z,noexecstack -Wl,--build-id=sha1 \
    -o "$OUT" render_probe.c || exit 1
echo "built: $OUT ($(stat -c %s "$OUT") bytes)"
echo

echo "== verify ELF =="
readelf -h "$OUT" | grep -E 'Class|Type|Machine' | sed 's/^/  /'
echo "  dynamic tags:"
readelf -d "$OUT" 2>/dev/null | grep -E 'NEEDED|SONAME|TEXTREL|FLAGS' | sed 's/^/    /' || true
if readelf -d "$OUT" | grep -q NEEDED; then echo "  !! FAIL: DT_NEEDED present"; exit 2; else echo "  OK: no DT_NEEDED (freestanding)"; fi
und=$(readelf -sW "$OUT" | awk '$7=="UND" && $4!="NOTYPE" {print}' | wc -l)
echo "  undefined func/object symbols: $und"
readelf -sW "$OUT" | awk '$7=="UND" && $4!="NOTYPE"' | sed 's/^/    /' || true
if [ "$und" -ne 0 ]; then echo "  !! FAIL: undefined symbols"; exit 3; else echo "  OK: no undefined symbols"; fi
echo
echo "== exported hook symbols =="
readelf -sW "$OUT" | awk '$4=="FUNC" && $7!="UND" {print "  ", $2, $3, $8}' | sort -k3 | head -40

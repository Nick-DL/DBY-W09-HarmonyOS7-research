#!/bin/bash
# build_launcher.sh — optional fallback launcher (see render_launcher.c / README §注入方式 C).
set -u
cd "$(dirname "$0")"
CLANG=${CLANG:-clang}
OUT=${OUT:-render_launcher}

"$CLANG" --target=aarch64-linux-gnu -O2 -static -no-pie -nostdlib \
    -fuse-ld=lld \
    -fno-builtin -fno-stack-protector -fno-asynchronous-unwind-tables -fno-unwind-tables \
    -Wl,-e,_start -Wl,-z,noexecstack -Wl,--build-id=sha1 \
    -o "$OUT" render_launcher.c || exit 1
echo "built: $OUT ($(stat -c %s "$OUT") bytes)"
readelf -h "$OUT" | grep -E 'Class|Type|Machine|Entry'
readelf -d "$OUT" 2>/dev/null | grep -E 'NEEDED' && echo "!! unexpected NEEDED" || echo "OK: static (no DT_NEEDED)"

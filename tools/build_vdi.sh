#!/usr/bin/env bash
# Portable offline build of the current source ABI. No device execution.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
P="$ROOT/work/graphics-vdi/prototype"
OUT="$ROOT/local/build-vdi"
CXX="${CXX:-clang++}"
LIBC="$ROOT/work/composer-probe-root/lib64/libc.so"
DONOR_CXX="$ROOT/work/composer-probe-root/lib64/libc++.so"
for f in "$LIBC" "$DONOR_CXX"; do
 if [[ ! -f "$f" ]]; then echo "Missing local donor prerequisite: $f; run tools/prepare_donor.py --group build first" >&2; exit 2; fi
done
mkdir -p "$OUT"
flags=(--target=aarch64-linux-gnu -fuse-ld=lld -ffreestanding -nostdinc -nostdlib -nostdinc++
 -fno-exceptions -fno-rtti -fno-stack-protector -fno-builtin -O2 -Wall -Wextra
 -Wno-unused-parameter -Wno-unused-function -I"$P/include" -fPIC -shared
 -Wl,--allow-shlib-undefined -Wl,--no-undefined-version -Wl,-z,defs)
"$CXX" "${flags[@]}" -DDBY_TRACE -DDBY_SOFTWARE_VSYNC -DDBY_NO_PANEL_COMMIT \
 -Wl,-soname,libdisplay_composer_vdi_impl.z.so -o "$OUT/libdisplay_composer_vdi_impl.z.so" \
 "$P/src/composer_dby.cpp" "$P/src/drm_backend.cpp" "$DONOR_CXX" "$LIBC"
"$CXX" "${flags[@]}" -DDBY_TRACE \
 -Wl,-soname,libdisplay_buffer_vdi_impl.z.so -o "$OUT/libdisplay_buffer_vdi_impl.z.so" \
 "$P/src/buffer_vdi_dby.cpp" "$P/src/drm_backend.cpp" "$DONOR_CXX" "$LIBC"
sha256sum "$OUT"/*.so
printf 'Built offline only. Composer has DBY_NO_PANEL_COMMIT.\n'

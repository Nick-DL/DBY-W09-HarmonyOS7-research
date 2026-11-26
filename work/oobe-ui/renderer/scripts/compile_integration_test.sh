#!/bin/bash
# O2 OOBE: offline integration compile test (no device).
# Copies the current boot-image preinit + fb_screen.h + splash assets into our
# build dir, applies the 2-hunk OOBE patch, and compiles with the same clang
# freestanding flags the real image build uses. Also compiles the unpatched base
# for the size delta, and produces integration/fb_screen_oobe.patch.
set -eu
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
R=$ROOT/work/oobe-ui/renderer
BI=$ROOT/work/boot-image/h7
OUT=$R/build/integration
BASE_DIR=$OUT/base
mkdir -p "$OUT" "$BASE_DIR"

# newest preinit in boot-image/h7
BASE=$(ls -v "$BI"/h7_preinit_v*.c | tail -1)
echo "== base preinit: $(basename "$BASE") =="

# --- pristine copies + patched copies ---
cp "$BASE" "$BASE_DIR/h7_preinit.c"
cp "$BI/fb_screen.h" "$BASE_DIR/fb_screen.h"
cp "$BI/font8x16.h" "$BASE_DIR/font8x16.h" 2>/dev/null || true
cp "$BI/splash_section.h" "$BASE_DIR/splash_section.h" 2>/dev/null || true

cp "$BASE" "$OUT/h7_preinit.c"
cp "$BI/fb_screen.h" "$OUT/fb_screen.h"
cp "$BI/font8x16.h" "$OUT/font8x16.h" 2>/dev/null || true
cp "$BI/splash_section.h" "$OUT/splash_section.h" 2>/dev/null || true
cp "$R/oobe_ui.h" "$R/oobe_ui_assets.h" "$OUT/"

echo "== [1/4] patch fb_screen.h copy =="
python3 "$R/integration/patch_fb_screen.py" \
  --base "$OUT/fb_screen.h" --out "$OUT/fb_screen.h" \
  --diff-out "$R/integration/fb_screen_oobe.patch"

CFLAGS="-target aarch64-linux-gnu -nostdlib -static -O2 -fno-stack-protector \
        -fno-builtin -fuse-ld=lld -Wl,-e,_start -I$OUT"

echo
echo "== [2/4] compile base (unpatched) =="
clang $CFLAGS -I"$BASE_DIR" -o "$BASE_DIR/init" "$BASE_DIR/h7_preinit.c" 2> "$BASE_DIR/compile.log" || {
  echo "base compile FAILED"; tail -20 "$BASE_DIR/compile.log"; exit 1; }
ls -la "$BASE_DIR/init"

echo
echo "== [3/4] compile with OOBE integration =="
clang $CFLAGS -o "$OUT/init" "$OUT/h7_preinit.c" 2> "$OUT/compile.log" || {
  echo "OOBE compile FAILED"; tail -40 "$OUT/compile.log"; exit 1; }
ls -la "$OUT/init"

echo
echo "== [4/4] verify ELF + evidence strings =="
{
  echo "# O2 OOBE integration compile test ($(date -u +%Y-%m-%dT%H:%M:%SZ))"
  echo "base preinit: $(basename "$BASE")"
  echo
  echo "## sizes"
  echo "base   : $(stat -c%s "$BASE_DIR/init") bytes"
  echo "oobe   : $(stat -c%s "$OUT/init") bytes"
  echo "delta  : $(( $(stat -c%s "$OUT/init") - $(stat -c%s "$BASE_DIR/init") )) bytes"
  echo
  echo "## oobe init ELF"
  file "$OUT/init"
  readelf -l "$OUT/init" | grep -E 'INTERP' && echo "FAIL: has INTERP" || echo "PASS: no INTERP"
  readelf -d "$OUT/init" 2>/dev/null | grep NEEDED && echo "FAIL: has NEEDED" || echo "PASS: no NEEDED"
  echo
  echo "## evidence strings in /init"
  for s in "/no-oobe" "oobe-snap-" "oobe touch devs" "oobe start" "oobe page" "oobe enter desktop"; do
    if strings -a "$OUT/init" | grep -qF -- "$s"; then echo "PASS string: $s"; else echo "FAIL string: $s"; exit 1; fi
  done
  echo
  echo "## symbols"
  nm "$OUT/init" | grep -E 'fb_oobe_run|oobe_draw$|oobe_input_event' || true
  echo
  echo "## compile warnings"
  grep -c 'warning:' "$OUT/compile.log" || true
  head -20 "$OUT/compile.log" || true
} | tee "$R/verification/integration-compile.txt"

echo
echo "== patch =="
cat "$R/integration/fb_screen_oobe.patch"
echo
echo "OOBE INTEGRATION COMPILE: PASS"

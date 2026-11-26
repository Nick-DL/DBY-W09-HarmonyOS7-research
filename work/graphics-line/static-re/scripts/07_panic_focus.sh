#!/bin/bash
# task-20: focused panic-path evidence: sde_dbg panic, plans, current test setup.
set -u
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
EV=$P/work/graphics-line/static-re/evidence
SRC=/var/tmp/matepad11-kernel4-h7src
[ -d "$SRC/techpack/display/msm" ] || SRC=/var/tmp/matepad11-kernel4-reference
{
echo "=== source tree used: $SRC ==="
echo
echo '=== A) sde_dbg.c panic() context ==='
F=$SRC/techpack/display/msm/sde_dbg.c
if [ -f "$F" ]; then
  sed -n '3540,3600p' "$F"; echo '......'; sed -n '3690,3745p' "$F"
else
  echo "missing $F"; find "$SRC" -name 'sde_dbg.c' 2>/dev/null | head
fi
echo
echo '=== B) who calls sde_dbg panic/reset? ==='
grep -rn 'sde_dbg.*panic\|panic_on_err\|reset_hw\|sde_dbg_reg_base_dump\|sde_dbg_ctrl' \
  "$SRC/techpack/display/msm" --include='*.c' --include='*.h' 2>/dev/null | head -40
echo
echo '=== C) BUG_ON/WARN_ON/panic in full techpack display (top files) ==='
grep -rcE 'BUG_ON|panic\(' "$SRC/techpack/display/msm"/*.c 2>/dev/null | grep -v ':0$' | sort -t: -k2 -rn | head -20
echo '--- samples from sde_crtc/plane/connector/encoder/kms ==='
for f in sde_crtc.c sde_plane.c sde_connector.c sde_encoder.c sde_kms.c sde_wb.c msm_drv.c drm_atomic.c; do
  [ -f "$SRC/techpack/display/msm/$f" ] || continue
  n=$(grep -cE 'BUG_ON|panic\(' "$SRC/techpack/display/msm/$f")
  echo "--- $f count=$n"
  grep -nE 'BUG_ON|panic\(' "$SRC/techpack/display/msm/$f" | head -8
done
echo
echo '=== D) current test plans (newest) ==='
ls -t "$P/work/lead-analysis/plans" 2>/dev/null | head -8
for f in $(ls -t "$P/work/lead-analysis/plans"/*.txt 2>/dev/null | head -3); do
  echo "--- $(basename "$f")"; cat "$f"
done
echo
echo '=== E) ds88 build/test scripts ==='
ls -la "$P/work/lead-analysis"/build_ds8*.sh 2>/dev/null
for f in $(ls -t "$P/work/lead-analysis"/build_ds8*.sh 2>/dev/null | head -2); do echo "--- $f"; cat "$f"; done
echo
echo '=== F) LD_PRELOAD / render service enablement in preinit v7x/v8x ==='
grep -nE 'LD_PRELOAD|librender_trace|render_service|trace_lite|RENDER_TRACE' \
  "$P/work/boot-image/h7/h7_preinit_v81.c" 2>/dev/null | head -30
echo
echo '=== G) any symlink/fake node pointing at real GPU/DRM devices in harness/preinit ==='
grep -rnE 'symlink|linkat|mknod' "$P/work/boot-image/h7/h7_preinit_v81.c" "$P/work/harness-v2" --include='*.c' --include='*.h' 2>/dev/null | grep -E 'dri|kgsl|hvgr|mali|ion|fb' | head -20
} > "$EV/07-panic-focused.txt" 2>&1
echo "wrote $EV/07-panic-focused.txt"
wc -l "$EV/07-panic-focused.txt"

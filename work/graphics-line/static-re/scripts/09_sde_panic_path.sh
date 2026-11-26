#!/bin/bash
# task-20: SDE display-error panic path details (defaults + call site).
set -u
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
EV=$P/work/graphics-line/static-re/evidence
SRC=/var/tmp/matepad11-kernel4-h7src
{
echo '=== 1) sde_dbg defaults (DEFAULT_PANIC / DEFAULT_DBG_CTRL / module params) ==='
grep -nE '#define DEFAULT_|DBG_CTRL_|panic_on_err|debugfs_ctrl|module_param' "$SRC/techpack/display/msm/sde_dbg.c" | head -60
echo
echo '=== 2) sde_dbg.h DBG_CTRL bit definitions ==='
grep -nE 'DBG_CTRL_|DEFAULT_' "$SRC/techpack/display/msm/sde_dbg.h" | head -40
echo
echo '=== 3) sde_crtc_reset_hw body + call site ==='
sed -n '3465,3515p' "$SRC/techpack/display/msm/sde/sde_crtc.c"
echo '...... call site ......'
sed -n '3615,3670p' "$SRC/techpack/display/msm/sde/sde_crtc.c"
echo
echo '=== 4) who else calls SDE_DBG_CTRL(..."panic"/"reset_hw")? ==='
grep -rn 'SDE_DBG_CTRL(' "$SRC/techpack/display/msm" --include='*.c' | grep -E 'panic|reset_hw|underrun' | head -20
echo
echo '=== 5) sde_dbg evtlog_status print (kmsg "panic:1") ==='
sed -n '4745,4765p' "$SRC/techpack/display/msm/sde_dbg.c"
echo
echo '=== 6) display error IRQ paths -> panic: sde_kms.c / sde_crtc.c error handlers ==='
grep -nE 'sde_dbg_dump\(|SDE_EVT32|under_run|underrun|panic|reset_hw|sde_crtc_handle_error|sde_crtc_check' \
  "$SRC/techpack/display/msm/sde/sde_crtc.c" 2>/dev/null | head -40
} > "$EV/09-sde-panic-path.txt" 2>&1
echo "wrote $EV/09-sde-panic-path.txt"
wc -l "$EV/09-sde-panic-path.txt"

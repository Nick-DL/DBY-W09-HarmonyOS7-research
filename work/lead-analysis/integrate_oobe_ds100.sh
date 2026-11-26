#!/bin/bash
# Integrate O2 OOBE renderer into fb_screen.h, build ds100 (base v75, no render service).
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
R=$P/work/oobe-ui/renderer
H=$P/work/boot-image/h7

cp "$R/oobe_ui.h" "$H/oobe_ui.h"
cp "$R/oobe_ui_assets.h" "$H/oobe_ui_assets.h"
ls -l "$H/oobe_ui.h" "$H/oobe_ui_assets.h"

cp "$H/fb_screen.h" "$H/fb_screen.h.before-oobe"
python3 "$R/integration/patch_fb_screen.py" --base "$H/fb_screen.h.before-oobe" --out "$H/fb_screen.h" \
  --diff-out /tmp/fb_screen_oobe_applied.patch
grep -n 'oobe_ui.h\|fb_oobe_run' "$H/fb_screen.h" | head

cd "$P"
bash work/harness-v2/tools/build_probe_image.sh --tag ds100 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v75.c 2>&1 | tail -5

#!/bin/bash
set -u
R=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui/renderer
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
echo "=== patch file ==="
cat "$R/integration/fb_screen_oobe.patch" 2>/dev/null
echo "=== patch script head ==="
sed -n '1,80p' "$R/integration/patch_fb_screen.py" 2>/dev/null
echo "=== current fb_screen.h relevant anchors ==="
grep -n 'splash_section.h\|fb_screen_child\|static void fb_screen_child\|ps.total\|use_drm' "$H/fb_screen.h" | head -20
echo "=== include area ==="
sed -n '190,200p' "$H/fb_screen.h"

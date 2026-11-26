#!/bin/bash
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
python3 - "$H" <<'PY'
import pathlib, sys
d = pathlib.Path(sys.argv[1])
s = (d / "fb_screen.h").read_text()
start_marker = '/*\n * legacy plane path:'
dbg = '/* ---------------- SDE/DRM debug dump ---------------- */'
i = s.index(start_marker)
j = s.index(dbg, i)
block = s[i:j]
s = s[:i] + s[j:]
anchor = 'static int fb_drm_init2('
k = s.index(anchor)
s = s[:k] + block + s[k:]
(d / "fb_screen.h").write_text(s)
print("moved legacy block before fb_drm_init2")
PY
grep -n 'legacy plane path\|static int fb_drm_init2\|fb_drm_legacy_setup' "$H/fb_screen.h" | head

#!/bin/bash
# Assemble fb_screen.h from clean sections (head/defines + base drawing + legacy DRM
# structs + two-plane atomic impl + tail (debug/proc/render/child)).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
python3 - "$H" <<'PY'
import pathlib, sys
d = pathlib.Path(sys.argv[1])
cur = (d / "fb_screen.h").read_text()
marker_drm = '/* ---------------- DRM uapi (4.19) ---------------- */'
marker_dbg = '/* ---------------- SDE/DRM debug dump ---------------- */'
head = cur[:cur.index(marker_drm)]
tail = cur[cur.index(marker_dbg):]
base = (d / "fb_screen_base.h").read_text()
legacy = (d / "fb_legacy_drm.h").read_text()
drm2 = (d / "drm2_section.h").read_text()
out = head + base + "\n" + legacy + "\n" + drm2 + "\n" + tail
(d / "fb_screen.h").write_text(out)
print("assembled fb_screen.h:", len(out), "bytes")
PY
grep -n 'static void fb_fill\|static int drm2_streq\|fb_drm_init2\|fb_drm_commit2\|fb_test_pattern' "$H/fb_screen.h" | head

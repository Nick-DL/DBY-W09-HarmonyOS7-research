#!/bin/bash
# v80 = v79 + optional /no-fb marker to disable the DRM/fb log child (isolate reset cause:
# our fb/DRM writes vs render_service). VDI injection is skipped by removing /data assets.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v79.c" "$H/h7_preinit_v80.c"
python3 - "$H/h7_preinit_v80.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
old = '''    if (!vdi_file_exists(VDI_DIR_A "/SELFTEST_ON"))'''
assert old in s
new = '''    if (!vdi_file_exists("/no-fb") && !vdi_file_exists(VDI_DIR_A "/SELFTEST_ON"))'''
s = s.replace(old, new, 1)
p.write_text(s)
print("v80 written")
PY
grep -n 'no-fb' "$H/h7_preinit_v80.c" | head

#!/bin/bash
# v96 = v95 + pre-open /dev/input/event2 in preinit (before H7 init runs) and pass the fd
# to the OOBE renderer (works around EACCES seen later in the fb child).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v95.c" "$H/h7_preinit_v96.c"
python3 - "$H/h7_preinit_v96.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

anchor = '#include "input_bringup_section.h"'
assert anchor in s
s = s.replace(anchor, anchor + '\nstatic int g_oobe_preopened_fd = -1;', 1)

anchor2 = '    input_diag();'
assert anchor2 in s
s = s.replace(anchor2, anchor2 + '''
    {
        g_oobe_preopened_fd = (int)sys4(SYS_openat, AT_FDCWD, (i64)"/dev/input/event2",
                                        O_RDONLY | O_NONBLOCK, 0);
        mlog("preopen touch fd", (i64)g_oobe_preopened_fd);
    }''', 1)
p.write_text(s)
print("v96 written")
PY

# patch oobe_ui.h: use the preopened fd for event2
python3 - "$H/oobe_ui.h" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
old = '''    mlog("oprobe enter", (i64)idx);
    fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)path, O_RDONLY | O_NONBLOCK, 0, 0, 0);
    mlog("oprobe open fd", (i64)fd);'''
assert old in s, "instrumented probe not found"
new = '''    mlog("oprobe enter", (i64)idx);
    if (idx == 2 && g_oobe_preopened_fd >= 0) {
        fd = g_oobe_preopened_fd;
        g_oobe_preopened_fd = -1;
        mlog("oprobe preopened fd", (i64)fd);
    } else {
        fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)path, O_RDONLY | O_NONBLOCK, 0, 0, 0);
        mlog("oprobe open fd", (i64)fd);
    }'''
s = s.replace(old, new, 1)
# declare the external variable near the top of oobe_ui.h (same TU)
anchor = '#define OOBE_SNAP_DIR "/cache/h7-bringup"'
assert anchor in s
s = s.replace(anchor, anchor + '\nextern int g_oobe_preopened_fd;', 1) if 'extern int g_oobe_preopened_fd' not in s else s
p.write_text(s)
print("oobe_ui.h patched for preopened fd")
PY
grep -n 'g_oobe_preopened_fd' "$H/h7_preinit_v96.c" "$H/oobe_ui.h" | head

cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
bash work/harness-v2/tools/build_probe_image.sh --tag ds107 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v96.c 2>&1 | tail -4

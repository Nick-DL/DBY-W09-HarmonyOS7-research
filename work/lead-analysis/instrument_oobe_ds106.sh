#!/bin/bash
# Instrument oobe_probe_event with mlog markers to find where it rejects event2.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
python3 - "$H/oobe_ui.h" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

old = '''    fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)path, O_RDONLY | O_NONBLOCK, 0, 0, 0);
    if (fd < 0) return 0;
    if (sys4(SYS_ioctl, fd, OOBE_EVIOCGBIT(0, 8), (i64)evbits, 0) < 0 || !oobe_bit(evbits, OOBE_EV_ABS)) {
        sys1(SYS_close, fd);
        return 0;
    }
    if (sys4(SYS_ioctl, fd, OOBE_EVIOCGBIT(OOBE_EV_ABS, 8), (i64)absbits, 0) < 0) {
        sys1(SYS_close, fd);
        return 0;
    }'''
assert old in s, "probe open/evbits block not found"
new = '''    mlog("oprobe enter", (i64)idx);
    fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)path, O_RDONLY | O_NONBLOCK, 0, 0, 0);
    mlog("oprobe open fd", (i64)fd);
    if (fd < 0) return 0;
    {
        i64 r = sys4(SYS_ioctl, fd, OOBE_EVIOCGBIT(0, 8), (i64)evbits, 0);
        mlog("oprobe gbit0 r", r);
        mlog("oprobe gbit0 b0", (i64)evbits[0]);
        if (r < 0 || !oobe_bit(evbits, OOBE_EV_ABS)) {
            sys1(SYS_close, fd);
            return 0;
        }
    }
    {
        i64 r = sys4(SYS_ioctl, fd, OOBE_EVIOCGBIT(OOBE_EV_ABS, 8), (i64)absbits, 0);
        mlog("oprobe gbitabs r", r);
        mlog("oprobe gbitabs b6", (i64)absbits[6]);
        if (r < 0) {
            sys1(SYS_close, fd);
            return 0;
        }
    }'''
s = s.replace(old, new, 1)
p.write_text(s)
print("oobe probe instrumented")
PY
grep -n 'oprobe' "$H/oobe_ui.h" | head

cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
bash work/harness-v2/tools/build_probe_image.sh --tag ds106 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v95.c 2>&1 | tail -4

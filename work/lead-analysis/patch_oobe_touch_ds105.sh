#!/bin/bash
# Patch boot-image oobe_ui.h: tolerant touch probe for input_mt_wrapper
# (log abs ranges; if ranges invalid but device name contains "input_mt", use defaults).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/oobe_ui.h" "$H/oobe_ui.h.before-touchfix"
python3 - "$H/oobe_ui.h" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

old = '''    oobe_zero(&xi, sizeof(xi));
    oobe_zero(&yi, sizeof(yi));
    if (sys4(SYS_ioctl, fd, OOBE_EVIOCGABS(xcode), (i64)&xi, 0) < 0 ||
        sys4(SYS_ioctl, fd, OOBE_EVIOCGABS(ycode), (i64)&yi, 0) < 0 ||
        xi.maximum <= xi.minimum || yi.maximum <= yi.minimum) {
        sys1(SYS_close, fd);
        return 0;
    }'''
assert old in s, "range check block not found"
new = '''    oobe_zero(&xi, sizeof(xi));
    oobe_zero(&yi, sizeof(yi));
    if (sys4(SYS_ioctl, fd, OOBE_EVIOCGABS(xcode), (i64)&xi, 0) < 0 ||
        sys4(SYS_ioctl, fd, OOBE_EVIOCGABS(ycode), (i64)&yi, 0) < 0) {
        sys1(SYS_close, fd);
        return 0;
    }
    /* tolerant fallback for Huawei input_mt_wrapper (range may be 0..0) */
    if (xi.maximum <= xi.minimum || yi.maximum <= yi.minimum) {
        char tnm[64];
        oobe_zero(tnm, sizeof(tnm));
        i64 nr = sys4(SYS_ioctl, fd, OOBE_EVIOCGNAME(sizeof(tnm) - 1), (i64)tnm, 0);
        int mt = 0;
        if (nr > 0) {
            for (int i = 0; i + 7 < 60 && tnm[i]; i++) {
                if (tnm[i] == 'i' && tnm[i+1] == 'n' && tnm[i+2] == 'p' &&
                    tnm[i+3] == 'u' && tnm[i+4] == 't' && tnm[i+5] == '_' &&
                    tnm[i+6] == 'm' && tnm[i+7] == 't') { mt = 1; break; }
            }
        }
        if (mt) {
            xi.minimum = 0; xi.maximum = 1599;
            yi.minimum = 0; yi.maximum = 2559;
            mlog("oobe mt fallback 1599x2559", (i64)xcode);
        } else {
            sys1(SYS_close, fd);
            return 0;
        }
    }
    mlog("oobe probe xcode", (i64)xcode);
    mlog("oobe probe xmax", (i64)xi.maximum);
    mlog("oobe probe ymax", (i64)yi.maximum);'''
s = s.replace(old, new, 1)
p.write_text(s)
print("oobe_ui.h touch fallback patched")
PY
grep -n 'input_mt_wrapper\|mt fallback' "$H/oobe_ui.h" | head

cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
bash work/harness-v2/tools/build_probe_image.sh --tag ds105 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v95.c 2>&1 | tail -4

#!/bin/bash
# Instrument property name bytes (ds34); also log target name bytes once.
set -eu
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/fb_screen.h
python3 - "$F" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
old = '''        if (i < 4) { mlog("drm2 getprop ret", rp); mlog("drm2 getprop pid", (i64)pr.prop_id); logboth("drm2 pname: "); logboth(pr.name); logboth("\\n"); }'''
new = '''        if (i < 6) {
            mlog("drm2 getprop ret", rp);
            mlog("drm2 getprop pid", (i64)pr.prop_id);
            mlog("drm2 n0", (i64)(unsigned char)pr.name[0]);
            mlog("drm2 n1", (i64)(unsigned char)pr.name[1]);
            mlog("drm2 n2", (i64)(unsigned char)pr.name[2]);
            mlog("drm2 n3", (i64)(unsigned char)pr.name[3]);
            mlog("drm2 n4", (i64)(unsigned char)pr.name[4]);
            mlog("drm2 n5", (i64)(unsigned char)pr.name[5]);
            mlog("drm2 n6", (i64)(unsigned char)pr.name[6]);
            mlog("drm2 n7", (i64)(unsigned char)pr.name[7]);
        }'''
assert old in s
s = s.replace(old, new, 1)
# log our desired name bytes once at first call
s = s.replace('''static unsigned long long drm2_get_prop_value(int fd, unsigned int obj_id,
                                              unsigned int obj_type,
                                              const char *name, unsigned int *prop_id_out) {''',
'''static int drm2_logged_target = 0;
static unsigned long long drm2_get_prop_value(int fd, unsigned int obj_id,
                                              unsigned int obj_type,
                                              const char *name, unsigned int *prop_id_out) {
    if (!drm2_logged_target) {
        drm2_logged_target = 1;
        mlog("drm2 t0", (i64)(unsigned char)name[0]);
        mlog("drm2 t1", (i64)(unsigned char)name[1]);
        mlog("drm2 t2", (i64)(unsigned char)name[2]);
        mlog("drm2 t3", (i64)(unsigned char)name[3]);
        mlog("drm2 t4", (i64)(unsigned char)name[4]);
        mlog("drm2 t5", (i64)(unsigned char)name[5]);
    }''')
p.write_text(s)
print("instrumented names")
PY
grep -n 'drm2 n0\|drm2 t0' "$F" | head

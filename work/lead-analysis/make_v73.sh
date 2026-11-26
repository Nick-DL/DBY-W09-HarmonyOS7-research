#!/bin/bash
# v73 = v72 + async delayed selftest with retries (panel/connector may not be ready early)
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v72.c" "$H/h7_preinit_v73.c"
python3 - "$H/h7_preinit_v73.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

old = '''        if (vdi_file_exists(VDI_DIR_A "/SELFTEST_ON")) {
            mlog("vdi selftest requested", 1);
            i64 sr = vdi_selftest(6);
            mlog("vdi selftest result", sr);
            status_log("vdi_selftest_result", sr);
        }'''
assert old in s
new = '''        if (vdi_file_exists(VDI_DIR_A "/SELFTEST_ON")) {
            mlog("vdi selftest requested", 1);
            /* async: wait for panel/connector, retry up to 3 times */
            i64 sp = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
            if (sp == 0) {
                i64 slept = 0;
                while (slept < 8000) {
                    struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                    ts.tv_sec = 0; ts.tv_nsec = 100 * 1000 * 1000;
                    sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                    slept += 100;
                }
                for (int attempt = 0; attempt < 3; attempt++) {
                    i64 sr = vdi_selftest(6);
                    status_log("vdi_selftest_result", sr);
                    mlog("vdi selftest result", sr);
                    if (sr == 0) break;
                    i64 sl = 0;
                    while (sl < 2000) {
                        struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                        ts.tv_sec = 0; ts.tv_nsec = 100 * 1000 * 1000;
                        sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                        sl += 100;
                    }
                }
                sys1(SYS_exit, 0);
            }
            mlog("vdi selftest async pid", sp);
        }'''
s = s.replace(old, new, 1)
p.write_text(s)
print("v73 written")
PY
grep -n 'vdi selftest async' "$H/h7_preinit_v73.c" | head

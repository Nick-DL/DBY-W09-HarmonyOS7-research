#!/bin/bash
# v72 = v71 + persistent diagnostics for the VDI selftest failure (node/open/ioctl/exit).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v71.c" "$H/h7_preinit_v72.c"
python3 - "$H/h7_preinit_v72.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# replace the simple injection call block with a diagnostic variant
old = '''    /* DBY VDI: replace Kirin composer/buffer VDI with our msm DRM/KMS versions */
    vdi_dri_nodes();
    mlog("vdi inject", vdi_inject());
    if (vdi_file_exists(VDI_DIR_A "/SELFTEST_ON")) {
        mlog("vdi selftest requested", 1);
        mlog("vdi selftest result", vdi_selftest(6));
    }'''
assert old in s
new = '''    /* DBY VDI: replace Kirin composer/buffer VDI with our msm DRM/KMS versions */
    {
        i64 mk1 = sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev/dri", 0755);
        i64 mk2 = sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/dri", 0755);
        i64 mn1 = sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/dri/card0", S_IFCHR | 0666, makedev(226, 0));
        i64 mn2 = sys4(SYS_mknodat, AT_FDCWD, (i64)"/usr/dev/dri/card0", S_IFCHR | 0666, makedev(226, 0));
        i64 ch1 = sys4(SYS_fchmodat, AT_FDCWD, (i64)"/dev/dri/card0", 0666, 0);
        i64 ch2 = sys4(SYS_fchmodat, AT_FDCWD, (i64)"/usr/dev/dri/card0", 0666, 0);
        int ofd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/dri/card0", 2 /*O_RDWR*/, 0, 0, 0, 0);
        status_log("vdi_mkdir_dev", mk1);
        status_log("vdi_mkdir_usrdev", mk2);
        status_log("vdi_mknod_dev", mn1);
        status_log("vdi_mknod_usrdev", mn2);
        status_log("vdi_chmod_dev", ch1);
        status_log("vdi_chmod_usrdev", ch2);
        status_log("vdi_open_card", ofd);
        if (ofd >= 0) sys1(SYS_close, ofd);
        mlog("vdi inject", vdi_inject());
        if (vdi_file_exists(VDI_DIR_A "/SELFTEST_ON")) {
            mlog("vdi selftest requested", 1);
            i64 sr = vdi_selftest(6);
            mlog("vdi selftest result", sr);
            status_log("vdi_selftest_result", sr);
        }
    }'''
s = s.replace(old, new, 1)
p.write_text(s)
print("v72 written")
PY
grep -n 'vdi_open_card\|vdi_selftest_result' "$H/h7_preinit_v72.c" | head

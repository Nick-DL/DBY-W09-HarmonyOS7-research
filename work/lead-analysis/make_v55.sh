#!/bin/bash
# v55: mount selinuxfs for H7 root (/usr/sys/fs/selinux) + permissive hint.
# H7 init loads SELinux policy and labels services from it; without selinuxfs
# its "Load Security Lable failed! system reboot!" path / param service init
# can fail (one of the AP_S_PANIC reset candidates).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v54.c" "$H/h7_preinit_v55.c"
python3 - "$H/h7_preinit_v55.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

anchor = '    mlog("mount usys", mount_retry("sysfs", "/usr/sys", "sysfs", 0, 0, "mount usys"));'
assert anchor in s
add = anchor + '''
    /* selinuxfs for H7 init (policy load + service security labels) */
    {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/sys/fs", 0755);
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/sys/fs/selinux", 0755);
        i64 sr = sys6(SYS_mount, (i64)"selinuxfs", (i64)"/usr/sys/fs/selinux",
                      (i64)"selinuxfs", 0, 0, 0);
        mlog("mount selinuxfs", sr);
        status_log("selinuxfs_mount", sr);
        if (sr == 0) {
            int ef = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/usr/sys/fs/selinux/enforce", 1, 0, 0, 0);
            if (ef >= 0) {
                i64 wr = sys3(SYS_write, ef, (i64)"0", 1);
                sys1(SYS_close, ef);
                status_log("selinux_enforce_write", wr);
            } else {
                status_log("selinux_enforce_open", ef);
            }
        }
    }'''
s = s.replace(anchor, add, 1)
p.write_text(s)
print("v55 written")
PY
grep -n 'selinuxfs' "$H/h7_preinit_v55.c" | head

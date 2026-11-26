#!/bin/bash
# v48: drop CAP_SYS_BOOT from the bounding set before exec'ing H7 init, so any
# static-init reboot() syscall (not caught by LD_PRELOAD) fails with EPERM.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v47.c" "$H/h7_preinit_v48.c"
python3 - "$H/h7_preinit_v48.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# add defines near SYS defines
anchor = '#define SYS_execve 221'
assert anchor in s
s = s.replace(anchor, anchor + '\n#define SYS_prctl_k 167\n#define PR_CAPBSET_DROP_k 24\n#define CAP_SYS_BOOT_k 22', 1)

# drop cap right before the execve of /bin/init
old = '''        sys3(SYS_execve, (i64)"/bin/init", (i64)argv, (i64)envp);'''
assert old in s
new = '''        /* static binaries (H7 init) ignore LD_PRELOAD; make any reboot()
         * syscall it issues fail by dropping CAP_SYS_BOOT from the bounding
         * set before exec (). */
        {
            i64 cr = sys6(SYS_prctl_k, PR_CAPBSET_DROP_k, CAP_SYS_BOOT_k, 0, 0, 0, 0);
            mlog("cap sys_boot drop", cr);
            status_log("cap_sys_boot_drop", cr);
        }
        sys3(SYS_execve, (i64)"/bin/init", (i64)argv, (i64)envp);'''
s = s.replace(old, new, 1)
p.write_text(s)
print("v48 written")
PY
grep -n 'CAP_SYS_BOOT_k\|cap sys_boot drop' "$H/h7_preinit_v48.c" | head

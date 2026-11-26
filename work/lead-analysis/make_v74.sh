#!/bin/bash
# v74 = v72 + (a) re-install the empty libinit_bootDetector stub (H7 bootfail supervision
#        was rebooting the device when our B0 services failed), (b) a late "dev refresh"
#        child that re-creates /usr/dev nodes before services start.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v72.c" "$H/h7_preinit_v74.c"
python3 - "$H/h7_preinit_v74.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# (a) re-add the bootdetector stub install right after the load_policy stub copy
anchor = '''        mlog("loadpolicy stub bytes", copy_file("/libload_policy_stub.so",
              "/mnt/ovl/upper/system/lib64/libload_policy.z.so"));'''
assert anchor in s
add = anchor + '''
        mlog("bootdetector stub bytes", copy_file("/stub_bootdetector.so",
              "/mnt/ovl/upper/system/lib64/init/libinit_bootDetector.z.so"));'''
s = s.replace(anchor, add, 1)

# (b) dev refresh child at 18s: force-recreate the /usr/dev nodes right before B0 services start
anchor2 = '    /* logger child */'
devfix = '''    /* late /dev refresh for B0 runner services (force unlink + mknod in chroot view) */
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            i64 slept = 0;
            while (slept < 18000) {
                struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                ts.tv_sec = 0; ts.tv_nsec = 100 * 1000 * 1000;
                sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                slept += 100;
            }
            const char *nodes[8];
            i64 shapes[8];
            nodes[0] = "/usr/dev/kmsg";    shapes[0] = makedev(1, 11);
            nodes[1] = "/usr/dev/null";    shapes[1] = makedev(1, 3);
            nodes[2] = "/usr/dev/zero";    shapes[2] = makedev(1, 5);
            nodes[3] = "/usr/dev/random";  shapes[3] = makedev(1, 8);
            nodes[4] = "/usr/dev/urandom"; shapes[4] = makedev(1, 9);
            nodes[5] = "/usr/dev/console"; shapes[5] = makedev(5, 1);
            nodes[6] = "/usr/dev/tty";     shapes[6] = makedev(5, 0);
            nodes[7] = "/usr/dev/ptmx";    shapes[7] = makedev(5, 2);
            int made = 0;
            for (int i = 0; i < 8; i++) {
                sys3(SYS_unlinkat, AT_FDCWD, (i64)nodes[i], 0);
                i64 r = sys4(SYS_mknodat, AT_FDCWD, (i64)nodes[i], S_IFCHR | 0666, shapes[i]);
                if (r == 0) made++;
                mlog(nodes[i], r);
            }
            sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/dri", 0755);
            sys3(SYS_unlinkat, AT_FDCWD, (i64)"/usr/dev/dri/card0", 0);
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/usr/dev/dri/card0", S_IFCHR | 0666, makedev(226, 0));
            status_log("devrefresh_made", made);
            sys1(SYS_exit, 0);
        }
        mlog("devrefresh pid", pid);
    }
''' + anchor2
assert anchor2 in s
s = s.replace(anchor2, devfix, 1)
p.write_text(s)
print("v74 written")
PY
grep -n 'bootdetector stub bytes\|devrefresh pid' "$H/h7_preinit_v74.c" | head

#!/bin/bash
# v68 = v67 + deeper PID1-view probe:
#  - compare mount namespaces (/proc/self/ns/mnt vs /proc/1/ns/mnt)
#  - stat/open /proc/1/root/system/bin/samgr from outside
#  - in a grandchild: chroot("/proc/1/root") and then stat /system/bin/samgr,
#    stat /system, /system/bin, /system/bin/param  (exact init-view reproduction)
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v67.c" "$H/h7_preinit_v68.c"
python3 - "$H/h7_preinit_v68.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# extend the pid1 probe block: insert extra checks right before its final close
anchor = '''            sys1(SYS_close, lf);
            sys1(SYS_exit, 0);
        }
        mlog("pid1 probe pid", pid);'''
assert anchor in s
extra = '''            /* ns comparison */
            {
                char n1[64], n2[64];
                i64 a = sys4(78, AT_FDCWD, (i64)"/proc/self/ns/mnt", (i64)n1, 60);
                i64 b2 = sys4(78, AT_FDCWD, (i64)"/proc/1/ns/mnt", (i64)n2, 60);
                write_cstr(lf, "self ns mnt -> ");
                if (a > 0) sys3(SYS_write, lf, (i64)n1, a); else write_int(lf, a);
                write_cstr(lf, "\\npid1 ns mnt -> ");
                if (b2 > 0) sys3(SYS_write, lf, (i64)n2, b2); else write_int(lf, b2);
                write_cstr(lf, "\\n");
            }
            /* stat/open samgr via /proc/1/root */
            {
                char sb[128];
                for (int k = 0; k < 128; k++) sb[k] = 0;
                i64 r = sys4(79, AT_FDCWD, (i64)"/proc/1/root/system/bin/samgr", (i64)sb, 0);
                write_cstr(lf, "stat /proc/1/root/system/bin/samgr -> ");
                write_int(lf, r);
                write_cstr(lf, "\\n");
                int f = (int)sys6(56 /*openat*/, AT_FDCWD, (i64)"/proc/1/root/system/bin/samgr", O_RDONLY, 0, 0, 0);
                write_cstr(lf, "open /proc/1/root/system/bin/samgr -> ");
                write_int(lf, f);
                write_cstr(lf, "\\n");
                if (f >= 0) sys1(SYS_close, f);
            }
            /* reproduce init view: chroot /proc/1/root then stat /system/bin/* */
            {
                i64 gp = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
                if (gp == 0) {
                    int f2 = open_wr("/mnt/cache/h7-bringup/pid1-view.log");
                    if (f2 >= 0) { sys3(24, f2, 1, 0); }
                    i64 cr = sys1(SYS_chroot, (i64)"/proc/1/root");
                    char m[64]; int mi = 0;
                    const char *pre = "chroot(/proc/1/root) -> ";
                    while (*pre) m[mi++] = *pre++;
                    m[mi] = 0;
                    write_cstr(f2 >= 0 ? f2 : 1, m);
                    write_int(f2 >= 0 ? f2 : 1, cr);
                    write_cstr(f2 >= 0 ? f2 : 1, "\\n");
                    const char *paths[4];
                    paths[0] = "/system";
                    paths[1] = "/system/bin";
                    paths[2] = "/system/bin/samgr";
                    paths[3] = "/system/bin/param";
                    for (int i = 0; i < 4; i++) {
                        char sb[128];
                        for (int k = 0; k < 128; k++) sb[k] = 0;
                        i64 r = sys4(79, AT_FDCWD, (i64)paths[i], (i64)sb, 0);
                        write_cstr(f2 >= 0 ? f2 : 1, paths[i]);
                        write_cstr(f2 >= 0 ? f2 : 1, " -> ");
                        write_int(f2 >= 0 ? f2 : 1, r);
                        write_cstr(f2 >= 0 ? f2 : 1, "\\n");
                    }
                    if (f2 >= 0) sys1(SYS_close, f2);
                    sys1(SYS_exit, 0);
                }
                sys1(SYS_wait4, gp, 0, 0, 0);
            }
            sys1(SYS_close, lf);
            sys1(SYS_exit, 0);
        }
        mlog("pid1 probe pid", pid);'''
s = s.replace(anchor, extra, 1)
p.write_text(s)
print("v68 written")
PY
grep -n 'pid1-view.log\|/proc/1/root/system/bin/samgr' "$H/h7_preinit_v68.c" | head

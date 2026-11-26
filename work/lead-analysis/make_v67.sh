#!/bin/bash
# v67 = v66 + a PID1-introspection child: dump what H7 init's root/mount ns looks
# like from outside (readlink /proc/1/root, listing /proc/1/root/system/bin,
# /proc/1/mountinfo, /proc/1/cwd, /proc/1/ns/mnt). Hypothesis: init's stat of
# /system/bin/* fails because init changed/pivoted its root or mount namespace.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v66.c" "$H/h7_preinit_v67.c"
python3 - "$H/h7_preinit_v67.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

anchor = '    /* logger child */'
helper = '''    /* PID1 introspection child: see what H7 init's root looks like from outside */
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            int slept = 0;
            while (slept < 12000) {
                struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                ts.tv_sec = 0; ts.tv_nsec = 100 * 1000 * 1000;
                sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                slept += 100;
            }
            int lf = open_wr("/mnt/cache/h7-bringup/pid1-probe.log");
            if (lf < 0) sys1(SYS_exit, 0);
            char b[2048];
            const char *paths[4];
            paths[0] = "/proc/1/root";
            paths[1] = "/proc/1/cwd";
            paths[2] = "/proc/1/ns/mnt";
            paths[3] = "/proc/1/exe";
            for (int i = 0; i < 4; i++) {
                i64 n = sys4(78 /*SYS_readlinkat*/, AT_FDCWD, (i64)paths[i], (i64)b, 512);
                write_cstr(lf, paths[i]);
                write_cstr(lf, " -> ");
                if (n > 0) sys3(SYS_write, lf, (i64)b, n);
                else write_int(lf, n);
                write_cstr(lf, "\\n");
            }
            /* list /proc/1/root/system/bin */
            int df = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/proc/1/root/system/bin", O_RDONLY | O_DIRECTORY, 0, 0, 0);
            write_cstr(lf, "open /proc/1/root/system/bin -> ");
            write_int(lf, df);
            write_cstr(lf, "\\n");
            if (df >= 0) {
                i64 n = sys3(SYS_getdents64, df, (i64)b, 2000);
                write_cstr(lf, "getdents64 -> ");
                write_int(lf, n);
                write_cstr(lf, "\\n");
                if (n > 0) sys3(SYS_write, lf, (i64)b, n);
                sys1(SYS_close, df);
            }
            /* mountinfo of PID1 */
            int mf = open_rd("/proc/1/mountinfo");
            write_cstr(lf, "\\n=== /proc/1/mountinfo ===\\n");
            if (mf >= 0) {
                i64 total = 0;
                for (;;) {
                    i64 n = sys3(SYS_read, mf, (i64)b, 2000);
                    if (n <= 0) break;
                    sys3(SYS_write, lf, (i64)b, n);
                    total += n;
                    if (total > 12000) break;
                }
                sys1(SYS_close, mf);
            }
            sys1(SYS_close, lf);
            sys1(SYS_exit, 0);
        }
        mlog("pid1 probe pid", pid);
    }
''' + anchor
assert anchor in s
s = s.replace(anchor, helper, 1)
p.write_text(s)
print("v67 written")
PY
grep -n 'pid1 probe pid\|pid1-probe.log' "$H/h7_preinit_v67.c" | head

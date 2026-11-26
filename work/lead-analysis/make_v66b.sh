#!/bin/bash
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v65.c" "$H/h7_preinit_v66.c"
python3 - "$H/h7_preinit_v66.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) retune existing helpers
s = s.replace('run_h7_tool("/system/bin/param", av, 22000, "/mnt/cache/h7-bringup/param-bootevent.log");',
              'run_h7_tool("/system/bin/param", av, 20000, "/mnt/cache/h7-bringup/param-bootevent.log");', 1)
s = s.replace('run_h7_tool("/system/bin/param", av, 30000, "/mnt/cache/h7-bringup/param-completed.log");\n            /* second helper reuses the same child? no: spawn separately below */',
              'run_h7_tool("/system/bin/param", av, 36000, "/mnt/cache/h7-bringup/param-completed.log");', 1)

# 2) h7.a helper (was h7.start.test)
s = s.replace('''            av[2] = (char *)"h7.start.test";
            av[3] = (char *)"1";
            av[4] = 0;
            run_h7_tool("/system/bin/param", av, 24000, "/mnt/cache/h7-bringup/param-test.log");''',
'''            av[2] = (char *)"h7.a";
            av[3] = (char *)"1";
            av[4] = 0;
            run_h7_tool("/system/bin/param", av, 24000, "/mnt/cache/h7-bringup/param-a.log");''', 1)

# 3) replace the dead dummy blocks with h7.b + h7.samgr + binder-probe helpers
dummy_start = s.index('    {\n        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);\n        if (pid == 0) {\n            /* dummy block to keep braces balanced */')
dummy_end = s.index('    /* logger child */')
repl = '''    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            char *av[5];
            av[0] = (char *)"/system/bin/param";
            av[1] = (char *)"set";
            av[2] = (char *)"h7.b";
            av[3] = (char *)"1";
            av[4] = 0;
            run_h7_tool("/system/bin/param", av, 28000, "/mnt/cache/h7-bringup/param-b.log");
            sys1(SYS_exit, 0);
        }
        mlog("param helper b pid", pid);
    }
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            char *av[5];
            av[0] = (char *)"/system/bin/param";
            av[1] = (char *)"set";
            av[2] = (char *)"h7.samgr";
            av[3] = (char *)"1";
            av[4] = 0;
            run_h7_tool("/system/bin/param", av, 32000, "/mnt/cache/h7-bringup/param-samgr.log");
            sys1(SYS_exit, 0);
        }
        mlog("param helper samgr pid", pid);
    }
    {
        /* binder feature probe (host root, static binary): /binder_probe */
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            int slept = 0;
            while (slept < 6000) {
                struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                ts.tv_sec = 0; ts.tv_nsec = 100 * 1000 * 1000;
                sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                slept += 100;
            }
            int lf = open_wr("/mnt/cache/h7-bringup/binder-probe.log");
            if (lf >= 0) { sys3(24 /*dup3*/, lf, 1, 0); sys3(24, lf, 2, 0); }
            char *ba[2]; ba[0] = (char *)"/binder_probe"; ba[1] = 0;
            char *be[2]; be[0] = (char *)"PATH=/"; be[1] = 0;
            sys3(SYS_execve, (i64)"/binder_probe", (i64)ba, (i64)be);
            sys1(SYS_exit, 0);
        }
        mlog("binder probe pid", pid);
    }

'''
s = s[:dummy_start] + repl + s[dummy_end:]

# 4) post-mount stat checks right before cap-drop block
anchor = '    /* static binaries (H7 init) ignore LD_PRELOAD; make any reboot() syscall'
assert anchor in s
chk = '''    /* post-mount stat checks: chroot /usr view of key binaries */
    {
        const char *paths[3];
        paths[0] = "/usr/system/bin/param";
        paths[1] = "/usr/system/bin/samgr";
        paths[2] = "/usr/system/bin/hwnffserver";
        for (int i = 0; i < 3; i++) {
            char sb[128];
            for (int k = 0; k < 128; k++) sb[k] = 0;
            i64 r = sys4(79 /*SYS_newfstatat*/, AT_FDCWD, (i64)paths[i], (i64)sb, 0);
            mlog(paths[i], r);
            status_log("stat2", r);
        }
    }
''' + anchor
s = s.replace(anchor, chk, 1)
p.write_text(s)
print("v66 written OK")
PY
grep -n 'h7.a\|h7.b\|h7.samgr\|binder probe pid\|stat2' "$H/h7_preinit_v66.c" | head -12

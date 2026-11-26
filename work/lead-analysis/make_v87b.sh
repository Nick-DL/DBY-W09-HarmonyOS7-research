#!/bin/bash
# v87 = v75 where the legacy "direct samgr probe" child is repurposed into a single
# render_service launcher with the auditor syscall probe + kmsg phase markers.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v75.c" "$H/h7_preinit_v87.c"
python3 - "$H/h7_preinit_v87.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# install /rdtrace.so into /usr just before chroot+exec init
anchor = '    /* chroot and exec the H7 second-stage init as PID1 */'
assert anchor in s, "chroot anchor not found"
s = s.replace(anchor, '    mlog("rdtrace bytes", copy_file("/rdtrace.so", "/usr/rdtrace.so"));\n' + anchor, 1)

# locate the direct samgr probe block
start = s.index('    /* direct samgr probe: late exec after H7 init has set up /dev & sockets */')
endmark = '        mlog("direct samgr probe pid", pid);\n    }\n'
e = s.index(endmark, start) + len(endmark)
oldblock = s[start:e]

newblock = '''    /* single render_service launcher (auditor syscall probe + kmsg markers) */
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            i64 slept = 0;
            while (slept < 20000) {
                struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                ts.tv_sec = 0; ts.tv_nsec = 100 * 1000 * 1000;
                sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                slept += 100;
            }
            sys1(SYS_chroot, (i64)"/usr");
            sys1(SYS_chdir, (i64)"/");
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/kmsg", S_IFCHR | 0660, makedev(1, 11));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/null", S_IFCHR | 0666, makedev(1, 3));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/zero", S_IFCHR | 0666, makedev(1, 5));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/random", S_IFCHR | 0666, makedev(1, 8));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/urandom", S_IFCHR | 0666, makedev(1, 9));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/console", S_IFCHR | 0666, makedev(5, 1));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/tty", S_IFCHR | 0666, makedev(5, 0));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/ptmx", S_IFCHR | 0666, makedev(5, 2));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/dri/card0", S_IFCHR | 0666, makedev(226, 0));
            {
                int mf = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", O_WRONLY, 0, 0, 0, 0);
                if (mf >= 0) {
                    const char *mk = "R87-EXEC-RENDER execve now\\n";
                    int ml = 0; while (mk[ml]) ml++;
                    sys3(SYS_write, mf, (i64)mk, ml);
                    sys1(SYS_close, mf);
                }
            }
            char *av[2];
            av[0] = (char *)"/system/bin/render_service";
            av[1] = 0;
            char *ev[8];
            ev[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
            ev[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
            ev[2] = (char *)"HOME=/";
            ev[3] = (char *)"LD_PRELOAD=/rdtrace.so";
            ev[4] = (char *)"RTRACE_TARGET=render_service";
            ev[5] = (char *)"RTRACE_FSYNC_MS=200";
            ev[6] = (char *)"RTRACE_LOG=/cache/h7-bringup/render-syscall.log";
            ev[7] = 0;
            sys3(SYS_execve, (i64)av[0], (i64)av, (i64)ev);
            sys1(SYS_exit, 0);
        }
        mlog("render probe pid", pid);
    }
'''
s = s[:start] + newblock + s[e:]
p.write_text(s)
print("v87 written ok")
PY
grep -n 'R87-EXEC-RENDER\|render probe pid\|rdtrace bytes' "$H/h7_preinit_v87.c" | head

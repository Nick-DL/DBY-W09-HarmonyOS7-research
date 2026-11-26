#!/bin/bash
# v89 = v87 with the render launcher child instrumented with ftrace (static tracepoints,
# filtered to the child pid), plus a dumper child that periodically saves the trace tail
# to /cache with fsync so evidence survives the reset.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v87.c" "$H/h7_preinit_v89.c"
python3 - "$H/h7_preinit_v89.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# ---------- 1) replace the render probe block with ftrace-instrumented version ----------
start = s.index('    /* single render_service launcher (auditor syscall probe + kmsg markers) */')
endmark = '        mlog("render probe pid", pid);\n    }\n'
end = s.index(endmark, start) + len(endmark)
newblock = '''    /* single render_service launcher with ftrace instrumentation */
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
            /* ftrace setup (before chroot, global tracefs paths) */
            {
                const char *td = "/sys/kernel/debug/tracing";
                char path[160];
                i64 self = sys1(174 /*gettid*/, 0);
                /* buffer size */
                {
                    const char *tail = "/buffer_size_kb"; int i = 0;
                    for (; td[i]; i++) path[i] = td[i];
                    for (int k = 0; tail[k]; k++) path[i + k] = tail[k];
                    path[i + 13] = 0;
                    int f = (int)sys4(SYS_openat, AT_FDCWD, (i64)path, O_WRONLY, 0);
                    if (f >= 0) { sys3(SYS_write, f, (i64)"8192", 4); sys1(SYS_close, f); }
                }
                /* clear trace */
                {
                    const char *tail = "/trace"; int i = 0;
                    for (; td[i]; i++) path[i] = td[i];
                    for (int k = 0; tail[k]; k++) path[i + k] = tail[k];
                    path[i + 7] = 0;
                    int f = (int)sys4(SYS_openat, AT_FDCWD, (i64)path, O_WRONLY | O_TRUNC, 0);
                    if (f >= 0) sys1(SYS_close, f);
                }
                /* set_event_pid = self */
                {
                    const char *tail = "/set_event_pid"; int i = 0;
                    for (; td[i]; i++) path[i] = td[i];
                    for (int k = 0; tail[k]; k++) path[i + k] = tail[k];
                    path[i + 14] = 0;
                    int f = (int)sys4(SYS_openat, AT_FDCWD, (i64)path, O_WRONLY, 0);
                    if (f >= 0) {
                        char nb[24]; int n = fb_u2s(nb, self);
                        sys3(SYS_write, f, (i64)nb, n);
                        sys1(SYS_close, f);
                    }
                }
                /* enable all tracepoint events (filtered to this pid) */
                {
                    const char *tail = "/events/enable"; int i = 0;
                    for (; td[i]; i++) path[i] = td[i];
                    for (int k = 0; tail[k]; k++) path[i + k] = tail[k];
                    path[i + 14] = 0;
                    int f = (int)sys4(SYS_openat, AT_FDCWD, (i64)path, O_WRONLY, 0);
                    if (f >= 0) { sys3(SYS_write, f, (i64)"1", 1); sys1(SYS_close, f); }
                }
                {
                    int mf = (int)sys4(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", O_WRONLY, 0);
                    if (mf >= 0) {
                        const char *mk = "R89-FTRACE-ON execve now\\n";
                        int ml = 0; while (mk[ml]) ml++;
                        sys3(SYS_write, mf, (i64)mk, ml);
                        sys1(SYS_close, mf);
                    }
                }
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
            char *av[2];
            av[0] = (char *)"/system/bin/render_service";
            av[1] = 0;
            char *ev[4];
            ev[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
            ev[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
            ev[2] = (char *)"HOME=/";
            ev[3] = 0;
            sys3(SYS_execve, (i64)av[0], (i64)av, (i64)ev);
            sys1(SYS_exit, 0);
        }
        mlog("ftrace render pid", pid);
    }
    /* ftrace dumper child: keep the tail of the trace in /cache (fsync every dump) */
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            static char tracebuf[300000];
            for (;;) {
                struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                ts.tv_sec = 0; ts.tv_nsec = 300 * 1000 * 1000;
                sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                int in = (int)sys4(SYS_openat, AT_FDCWD, (i64)"/sys/kernel/debug/tracing/trace", O_RDONLY, 0);
                if (in < 0) continue;
                i64 total = 0;
                for (;;) {
                    i64 n = sys3(SYS_read, in, (i64)(tracebuf + total), 60000);
                    if (n <= 0) break;
                    total += n;
                    if (total > 290000) break;
                }
                sys1(SYS_close, in);
                if (total <= 0) continue;
                i64 off = 0;
                if (total > 262144) off = total - 262144;
                int out = (int)sys6(SYS_openat, AT_FDCWD,
                                    (i64)"/mnt/cache/h7-bringup/ftrace-last.txt",
                                    0x241 /*O_WRONLY|O_CREAT|O_TRUNC*/,
                                    0644, 0, 0, 0);
                if (out >= 0) {
                    i64 rem = total - off;
                    while (rem > 0) {
                        i64 w = sys3(SYS_write, out, (i64)(tracebuf + off), rem);
                        if (w <= 0) break;
                        off += w; rem -= w;
                    }
                    sys1(82 /*fsync*/, out);
                    sys1(SYS_close, out);
                }
            }
            sys1(SYS_exit, 0);
        }
        mlog("ftrace dumper pid", pid);
    }
'''
s = s[:start] + newblock + s[end:]
p.write_text(s)
print("v89 written")
PY
grep -n 'R89-FTRACE-ON\|ftrace dumper pid\|ftrace render pid' "$H/h7_preinit_v89.c" | head

#!/bin/bash
# v70 = v69 + direct samgr probe:
#   child A: at 18s, chroot /usr, create common /dev nodes, exec /system/bin/samgr
#            (stdout/stderr -> /cache/h7-bringup/samgr-test.log)
#   child B: at 25/35/60s, scan /proc for comm==samgr, sample alive + binder fd count,
#            write /cache/h7-bringup/samgr-status.log
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v69.c" "$H/h7_preinit_v70.c"
python3 - "$H/h7_preinit_v70.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

anchor = '    /* logger child */'
block = r'''    /* direct samgr probe: late exec after H7 init has set up /dev & sockets */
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
            int lf = open_wr("/mnt/cache/h7-bringup/samgr-test.log");
            if (lf >= 0) { sys3(24, lf, 1, 0); sys3(24, lf, 2, 0); }
            sys1(SYS_chroot, (i64)"/usr");
            sys1(SYS_chdir, (i64)"/");
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/kmsg", S_IFCHR | 0660, makedev(1, 11));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/null", S_IFCHR | 0666, makedev(1, 3));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/zero", S_IFCHR | 0666, makedev(1, 5));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/random", S_IFCHR | 0666, makedev(1, 8));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/urandom", S_IFCHR | 0666, makedev(1, 9));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/console", S_IFCHR | 0660, makedev(5, 1));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/tty", S_IFCHR | 0666, makedev(5, 0));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/ptmx", S_IFCHR | 0666, makedev(5, 2));
            char *av[2];
            av[0] = (char *)"/system/bin/samgr";
            av[1] = 0;
            char *ev[4];
            ev[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
            ev[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
            ev[2] = (char *)"HOME=/";
            ev[3] = 0;
            sys3(SYS_execve, (i64)av[0], (i64)av, (i64)ev);
            sys1(SYS_exit, 0);
        }
        mlog("direct samgr probe pid", pid);
    }
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            int lf = open_wr("/mnt/cache/h7-bringup/samgr-status.log");
            i64 marks[3];
            marks[0] = 25000; marks[1] = 35000; marks[2] = 60000;
            i64 slept = 0;
            int mi = 0;
            while (mi < 3) {
                struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                ts.tv_sec = 0; ts.tv_nsec = 100 * 1000 * 1000;
                sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                slept += 100;
                if (slept < marks[mi]) continue;
                /* scan /proc for comm == samgr */
                int found = 0, binder_fds = 0, pid_seen = 0;
                int df = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/proc", O_RDONLY | O_DIRECTORY, 0, 0, 0);
                if (df >= 0) {
                    char dbuf[4096];
                    for (;;) {
                        i64 n = sys3(SYS_getdents64, df, (i64)dbuf, 4000);
                        if (n <= 0) break;
                        i64 off = 0;
                        while (off < n) {
                            unsigned short reclen = *(unsigned short *)(dbuf + off + 16);
                            const char *nm = dbuf + off + 19;
                            int is_num = 1;
                            for (const char *q = nm; *q; q++) if (*q < '0' || *q > '9') { is_num = 0; break; }
                            if (is_num) {
                                char cp[64];
                                int ci = 0;
                                const char *pre = "/proc/";
                                while (*pre) cp[ci++] = *pre++;
                                for (const char *q = nm; *q && ci < 50; q++) cp[ci++] = *q;
                                const char *suf = "/comm";
                                while (*suf) cp[ci++] = *suf++;
                                cp[ci] = 0;
                                int cf = open_rd(cp);
                                if (cf >= 0) {
                                    char cbuf[32];
                                    i64 cn = sys3(SYS_read, cf, (i64)cbuf, 30);
                                    sys1(SYS_close, cf);
                                    if (cn > 4 && cbuf[0] == 's' && cbuf[1] == 'a' && cbuf[2] == 'm' && cbuf[3] == 'g' && cbuf[4] == 'r') {
                                        found = 1;
                                        /* count binder fds by scanning /proc/<pid>/fd readlinks */
                                        char fdpath[64]; int fi = 0;
                                        const char *pre2 = "/proc/";
                                        while (*pre2) fdpath[fi++] = *pre2++;
                                        for (const char *q = nm; *q && fi < 50; q++) fdpath[fi++] = *q;
                                        const char *suf2 = "/fd";
                                        while (*suf2) fdpath[fi++] = *suf2++;
                                        fdpath[fi] = 0;
                                        int fdf = (int)sys6(SYS_openat, AT_FDCWD, (i64)fdpath, O_RDONLY | O_DIRECTORY, 0, 0, 0);
                                        if (fdf >= 0) {
                                            char fdb[2048];
                                            for (;;) {
                                                i64 fn = sys3(SYS_getdents64, fdf, (i64)fdb, 2000);
                                                if (fn <= 0) break;
                                                i64 fo = 0;
                                                while (fo < fn) {
                                                    unsigned short rl = *(unsigned short *)(fdb + fo + 16);
                                                    const char *fname = fdb + fo + 19;
                                                    int is_n2 = 1;
                                                    for (const char *q = fname; *q; q++) if (*q < '0' || *q > '9') { is_n2 = 0; break; }
                                                    if (is_n2) {
                                                        char lp[80]; int li = 0;
                                                        const char *pre3 = "/proc/";
                                                        while (*pre3) lp[li++] = *pre3++;
                                                        for (const char *q = nm; *q && li < 50; q++) lp[li++] = *q;
                                                        const char *m3 = "/fd/";
                                                        while (*m3) lp[li++] = *m3++;
                                                        for (const char *q = fname; *q && li < 70; q++) lp[li++] = *q;
                                                        lp[li] = 0;
                                                        char lb[128]; int lbi = 0;
                                                        i64 ln = sys4(78, AT_FDCWD, (i64)lp, (i64)lb, 100);
                                                        if (ln > 0) {
                                                            for (i64 k2 = 0; k2 + 6 <= ln; k2++) {
                                                                if (lb[k2]=='b'&&lb[k2+1]=='i'&&lb[k2+2]=='n'&&lb[k2+3]=='d'&&lb[k2+4]=='e'&&lb[k2+5]=='r') binder_fds++;
                                                            }
                                                        }
                                                    }
                                                    fo += rl;
                                                }
                                            }
                                            sys1(SYS_close, fdf);
                                        }
                                    }
                                }
                            }
                            off += reclen;
                        }
                    }
                    sys1(SYS_close, df);
                }
                char sb[128]; int si = 0;
                const char *t1 = "t=";
                while (*t1) sb[si++] = *t1++;
                si += (int)fb_u2s(sb + si, (u64)slept);
                const char *t2 = "ms samgr_alive=";
                while (*t2) sb[si++] = *t2++;
                sb[si++] = (char)('0' + found);
                const char *t3 = " binder_fds=";
                while (*t3) sb[si++] = *t3++;
                si += (int)fb_u2s(sb + si, (u64)binder_fds);
                sb[si++] = '\n';
                sys3(SYS_write, lf, (i64)sb, si);
                mlog("samgr sample", (found * 100) + binder_fds);
                mi++;
            }
            sys1(SYS_close, lf);
            sys1(SYS_exit, 0);
        }
        mlog("samgr sampler pid", pid);
    }
''' + anchor
assert anchor in s
s = s.replace(anchor, block, 1)
p.write_text(s)
print("v70 written")
PY
grep -n 'direct samgr probe\|samgr sampler' "$H/h7_preinit_v70.c" | head

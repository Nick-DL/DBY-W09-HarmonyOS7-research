#!/bin/bash
# v76 = v75 + "root service runner" children: after 20s, chroot /usr, fix /dev nodes,
# exec samgr (root) and 3s later hdf_devmgr (root); plus a sampler writing
# /cache/h7-bringup/root-svc-status.log (alive + binder fd count per service).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v75.c" "$H/h7_preinit_v76.c"
python3 - "$H/h7_preinit_v76.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

anchor = '    /* logger child */'
block = r'''    /* root-mode service runner for bring-up (bypasses non-root binderfs permission issue) */
    {
        const char *svc_paths[2];
        i64 svc_delays[2];
        const char *svc_tags[2];
        svc_paths[0] = "/system/bin/samgr";      svc_delays[0] = 20000; svc_tags[0] = "root-samgr";
        svc_paths[1] = "/system/bin/hdf_devmgr"; svc_delays[1] = 23000; svc_tags[1] = "root-hdf";
        for (int si = 0; si < 2; si++) {
            i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
            if (pid == 0) {
                i64 slept = 0;
                while (slept < svc_delays[si]) {
                    struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                    ts.tv_sec = 0; ts.tv_nsec = 100 * 1000 * 1000;
                    sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                    slept += 100;
                }
                sys1(SYS_chroot, (i64)"/usr");
                sys1(SYS_chdir, (i64)"/");
                sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev/dri", 0755);
                sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev/binderfs", 0755);
                sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev/unix/socket", 0777);
                sys3(SYS_unlinkat, AT_FDCWD, (i64)"/dev/kmsg", 0);
                sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/kmsg", S_IFCHR | 0666, makedev(1, 11));
                sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/null", S_IFCHR | 0666, makedev(1, 3));
                sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/zero", S_IFCHR | 0666, makedev(1, 5));
                sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/random", S_IFCHR | 0666, makedev(1, 8));
                sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/urandom", S_IFCHR | 0666, makedev(1, 9));
                sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/console", S_IFCHR | 0666, makedev(5, 1));
                sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/tty", S_IFCHR | 0666, makedev(5, 0));
                sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/ptmx", S_IFCHR | 0666, makedev(5, 2));
                sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/dri/card0", S_IFCHR | 0666, makedev(226, 0));
                sys3(SYS_unlinkat, AT_FDCWD, (i64)"/dev/binder", 0);
                sys3(SYS_symlinkat, (i64)"binderfs/binder", AT_FDCWD, (i64)"/dev/binder");
                int lf = open_wr(si == 0 ? "/mnt/cache/h7-bringup/root-samgr.log"
                                        : "/mnt/cache/h7-bringup/root-hdf.log");
                if (lf >= 0) { sys3(24, lf, 1, 0); sys3(24, lf, 2, 0); }
                char *av[2];
                av[0] = (char *)svc_paths[si];
                av[1] = 0;
                char *ev[4];
                ev[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
                ev[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
                ev[2] = (char *)"HOME=/";
                ev[3] = 0;
                sys3(SYS_execve, (i64)av[0], (i64)av, (i64)ev);
                sys1(SYS_exit, 0);
            }
            mlog(svc_tags[si], pid);
        }
    }
    /* status sampler for the two root services */
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            int lf = open_wr("/mnt/cache/h7-bringup/root-svc-status.log");
            i64 slept = 0;
            for (int round = 0; round < 14; round++) {
                while (slept < (i64)(26000 + round * 8000)) {
                    struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                    ts.tv_sec = 0; ts.tv_nsec = 100 * 1000 * 1000;
                    sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                    slept += 100;
                }
                int n_samgr = 0, n_hdf = 0, b_samgr = 0, b_hdf = 0;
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
                                char cp[64]; int ci = 0;
                                const char *pre = "/proc/";
                                while (*pre) cp[ci++] = *pre++;
                                for (const char *q = nm; *q && ci < 50; q++) cp[ci++] = *q;
                                const char *suf = "/comm";
                                while (*suf) cp[ci++] = *suf++;
                                cp[ci] = 0;
                                int cf = open_rd(cp);
                                char cbuf[32]; i64 cn = 0;
                                if (cf >= 0) { cn = sys3(SYS_read, cf, (i64)cbuf, 30); sys1(SYS_close, cf); }
                                int is_samgr = 0, is_hdf = 0;
                                if (cn >= 5) {
                                    if (cbuf[0]=='s'&&cbuf[1]=='a'&&cbuf[2]=='m'&&cbuf[3]=='g'&&cbuf[4]=='r') is_samgr = 1;
                                    if (cn >= 10 && cbuf[0]=='h'&&cbuf[1]=='d'&&cbuf[2]=='f'&&cbuf[3]=='_'&&cbuf[4]=='d'&&cbuf[5]=='e'&&cbuf[6]=='v'&&cbuf[7]=='m'&&cbuf[8]=='g'&&cbuf[9]=='r') is_hdf = 1;
                                }
                                if (is_samgr || is_hdf) {
                                    /* count binder fds */
                                    char fdpath[64]; int fi = 0;
                                    const char *p2 = "/proc/";
                                    while (*p2) fdpath[fi++] = *p2++;
                                    for (const char *q = nm; *q && fi < 50; q++) fdpath[fi++] = *q;
                                    const char *p3 = "/fd";
                                    while (*p3) fdpath[fi++] = *p3++;
                                    fdpath[fi] = 0;
                                    int fdf = (int)sys6(SYS_openat, AT_FDCWD, (i64)fdpath, O_RDONLY | O_DIRECTORY, 0, 0, 0);
                                    int bcnt = 0;
                                    if (fdf >= 0) {
                                        char fb[2048];
                                        for (;;) {
                                            i64 fn = sys3(SYS_getdents64, fdf, (i64)fb, 2000);
                                            if (fn <= 0) break;
                                            i64 fo = 0;
                                            while (fo < fn) {
                                                unsigned short rl = *(unsigned short *)(fb + fo + 16);
                                                const char *fname = fb + fo + 19;
                                                int is_n2 = 1;
                                                for (const char *q = fname; *q; q++) if (*q < '0' || *q > '9') { is_n2 = 0; break; }
                                                if (is_n2) {
                                                    char lp[80]; int li = 0;
                                                    const char *p4 = "/proc/";
                                                    while (*p4) lp[li++] = *p4++;
                                                    for (const char *q = nm; *q && li < 50; q++) lp[li++] = *q;
                                                    const char *p5 = "/fd/";
                                                    while (*p5) lp[li++] = *p5++;
                                                    for (const char *q = fname; *q && li < 70; q++) lp[li++] = *q;
                                                    lp[li] = 0;
                                                    char lb[128];
                                                    i64 ln = sys4(78 /*readlinkat*/, AT_FDCWD, (i64)lp, (i64)lb, 100);
                                                    if (ln > 0) {
                                                        for (i64 k2 = 0; k2 + 6 <= ln; k2++) {
                                                            if (lb[k2]=='b'&&lb[k2+1]=='i'&&lb[k2+2]=='n'&&lb[k2+3]=='d'&&lb[k2+4]=='e'&&lb[k2+5]=='r') bcnt++;
                                                        }
                                                    }
                                                }
                                                fo += rl;
                                            }
                                        }
                                        sys1(SYS_close, fdf);
                                    }
                                    if (is_samgr) { n_samgr++; b_samgr += bcnt; }
                                    if (is_hdf) { n_hdf++; b_hdf += bcnt; }
                                }
                            }
                            off += reclen;
                        }
                    }
                    sys1(SYS_close, df);
                }
                char sb[128]; int si2 = 0;
                const char *h1 = "t=";
                while (*h1) sb[si2++] = *h1++;
                si2 += (int)fb_u2s(sb + si2, (i64)slept);
                const char *h2 = "ms samgr=";
                while (*h2) sb[si2++] = *h2++;
                sb[si2++] = (char)('0' + n_samgr);
                const char *h3 = " hdf=";
                while (*h3) sb[si2++] = *h3++;
                sb[si2++] = (char)('0' + n_hdf);
                const char *h4 = " binder_samgr=";
                while (*h4) sb[si2++] = *h4++;
                si2 += (int)fb_u2s(sb + si2, (i64)b_samgr);
                const char *h5 = " binder_hdf=";
                while (*h5) sb[si2++] = *h5++;
                si2 += (int)fb_u2s(sb + si2, (i64)b_hdf);
                sb[si2++] = '\n';
                if (lf >= 0) sys3(SYS_write, lf, (i64)sb, si2);
                mlog("rootsvc sample", (n_samgr * 1000) + (n_hdf * 100) + (b_samgr * 10) + b_hdf);
            }
            if (lf >= 0) sys1(SYS_close, lf);
            sys1(SYS_exit, 0);
        }
        mlog("root-svc sampler pid", pid);
    }
''' + anchor
assert anchor in s
s = s.replace(anchor, block, 1)
p.write_text(s)
print("v76 written")
PY
grep -n 'root-svc sampler pid\|root-samgr\|root-svc-status' "$H/h7_preinit_v76.c" | head

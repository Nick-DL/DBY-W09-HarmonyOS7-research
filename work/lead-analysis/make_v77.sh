#!/bin/bash
# v77 = v76 + root-run composer_host and allocator_host after samgr/hdf, and a
# sampler counting all four services + binder fds.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v76.c" "$H/h7_preinit_v77.c"
python3 - "$H/h7_preinit_v77.c" <<'PY'
import pathlib, sys, re
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) replace the 2-service root runner block with a 4-service table incl argv
start = s.index('    /* root-mode service runner for bring-up')
end = s.index('    /* status sampler for the two root services */')
newblock = r'''    /* root-mode service runner for bring-up (samgr/hdf/composer/allocator) */
    {
        const char *svc_tags[4];
        i64 svc_delays[4];
        const char *svc_paths[4];
        const char *svc_argv[4][8];
        const char *svc_argp[4];
        svc_tags[0] = "root-samgr";       svc_delays[0] = 20000;
        svc_paths[0] = "/system/bin/samgr";
        svc_argv[0][0] = "/system/bin/samgr"; svc_argv[0][1] = 0;
        svc_argp[0] = 0;
        svc_tags[1] = "root-hdf";         svc_delays[1] = 22000;
        svc_paths[1] = "/system/bin/hdf_devmgr";
        svc_argv[1][0] = "/system/bin/hdf_devmgr"; svc_argv[1][1] = 0;
        svc_argp[1] = 0;
        svc_tags[2] = "root-composer";    svc_delays[2] = 24000;
        svc_paths[2] = "/vendor/bin/hdf_devhost";
        svc_argv[2][0] = "/vendor/bin/hdf_devhost"; svc_argv[2][1] = "-i"; svc_argv[2][2] = "12";
        svc_argv[2][3] = "-n"; svc_argv[2][4] = "composer_host"; svc_argv[2][5] = "-p";
        svc_argv[2][6] = "-8"; svc_argv[2][7] = 0;
        svc_argp[2] = 0;
        svc_tags[3] = "root-allocator";   svc_delays[3] = 26000;
        svc_paths[3] = "/vendor/bin/hdf_devhost";
        svc_argv[3][0] = "/vendor/bin/hdf_devhost"; svc_argv[3][1] = "-i"; svc_argv[3][2] = "11";
        svc_argv[3][3] = "-n"; svc_argv[3][4] = "allocator_host"; svc_argv[3][5] = 0;
        svc_argp[3] = 0;
        for (int si = 0; si < 4; si++) {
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
                int lf;
                if (si == 0) lf = open_wr("/mnt/cache/h7-bringup/root-samgr.log");
                else if (si == 1) lf = open_wr("/mnt/cache/h7-bringup/root-hdf.log");
                else if (si == 2) lf = open_wr("/mnt/cache/h7-bringup/root-composer.log");
                else lf = open_wr("/mnt/cache/h7-bringup/root-allocator.log");
                if (lf >= 0) { sys3(24, lf, 1, 0); sys3(24, lf, 2, 0); }
                char *ev[4];
                ev[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
                ev[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
                ev[2] = (char *)"HOME=/";
                ev[3] = 0;
                sys3(SYS_execve, (i64)svc_paths[si], (i64)svc_argv[si], (i64)ev);
                sys1(SYS_exit, 0);
            }
            mlog(svc_tags[si], pid);
        }
    }
'''
s = s[:start] + newblock + s[end:]

# 2) extend the sampler: replace its matching/labels. Simple approach: add counts of
#    composer_host/allocator_host and print them; patch comm compare block.
s = s.replace('int n_samgr = 0, n_hdf = 0, b_samgr = 0, b_hdf = 0;',
              'int n_samgr = 0, n_hdf = 0, n_comp = 0, n_alloc = 0, b_samgr = 0, b_hdf = 0;')
# widen is_hdf to also detect composer/allocator (case-based)
old_match = '''                                int is_samgr = 0, is_hdf = 0;
                                if (cn >= 5) {
                                    if (cbuf[0]=='s'&&cbuf[1]=='a'&&cbuf[2]=='m'&&cbuf[3]=='g'&&cbuf[4]=='r') is_samgr = 1;
                                    if (cn >= 10 && cbuf[0]=='h'&&cbuf[1]=='d'&&cbuf[2]=='f'&&cbuf[3]=='_'&&cbuf[4]=='d'&&cbuf[5]=='e'&&cbuf[6]=='v'&&cbuf[7]=='m'&&cbuf[8]=='g'&&cbuf[9]=='r') is_hdf = 1;
                                }
                                if (is_samgr || is_hdf) {'''
new_match = '''                                int is_samgr = 0, is_hdf = 0, is_comp = 0, is_alloc = 0;
                                if (cn >= 5) {
                                    if (cbuf[0]=='s'&&cbuf[1]=='a'&&cbuf[2]=='m'&&cbuf[3]=='g'&&cbuf[4]=='r') is_samgr = 1;
                                    if (cn >= 10 && cbuf[0]=='h'&&cbuf[1]=='d'&&cbuf[2]=='f'&&cbuf[3]=='_'&&cbuf[4]=='d'&&cbuf[5]=='e'&&cbuf[6]=='v'&&cbuf[7]=='m'&&cbuf[8]=='g'&&cbuf[9]=='r') is_hdf = 1;
                                    if (cn >= 13 && cbuf[0]=='c'&&cbuf[1]=='o'&&cbuf[2]=='m'&&cbuf[3]=='p'&&cbuf[4]=='o'&&cbuf[5]=='s'&&cbuf[6]=='e'&&cbuf[7]=='r'&&cbuf[8]=='_'&&cbuf[9]=='h') is_comp = 1;
                                    if (cn >= 14 && cbuf[0]=='a'&&cbuf[1]=='l'&&cbuf[2]=='l'&&cbuf[3]=='o'&&cbuf[4]=='c'&&cbuf[5]=='a'&&cbuf[6]=='t'&&cbuf[7]=='o'&&cbuf[8]=='r'&&cbuf[9]=='_') is_alloc = 1;
                                }
                                if (is_samgr || is_hdf || is_comp || is_alloc) {'''
assert old_match in s
s = s.replace(old_match, new_match, 1)
s = s.replace('''                                    if (is_samgr) { n_samgr++; b_samgr += bcnt; }
                                    if (is_hdf) { n_hdf++; b_hdf += bcnt; }''',
'''                                    if (is_samgr) { n_samgr++; b_samgr += bcnt; }
                                    if (is_hdf) { n_hdf++; b_hdf += bcnt; }
                                    if (is_comp) n_comp++;
                                    if (is_alloc) n_alloc++;''')
# output line
old_out = '''                const char *h5 = " binder_hdf=";
                while (*h5) sb[si2++] = *h5++;
                si2 += (int)fb_u2s(sb + si2, (i64)b_hdf);
                sb[si2++] = '\\n';'''
new_out = '''                const char *h5 = " binder_hdf=";
                while (*h5) sb[si2++] = *h5++;
                si2 += (int)fb_u2s(sb + si2, (i64)b_hdf);
                const char *h6 = " comp=";
                while (*h6) sb[si2++] = *h6++;
                sb[si2++] = (char)('0' + n_comp);
                const char *h7 = " alloc=";
                while (*h7) sb[si2++] = *h7++;
                sb[si2++] = (char)('0' + n_alloc);
                sb[si2++] = '\\n';'''
assert old_out in s
s = s.replace(old_out, new_out, 1)
p.write_text(s)
print("v77 written")
PY
grep -n 'root-composer\|comp=' "$H/h7_preinit_v77.c" | head

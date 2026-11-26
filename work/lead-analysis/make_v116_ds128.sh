#!/bin/bash
# v116 = v115 (symlink fix) + root-mode H7 service chain:
#   samgr -> hdf_devmgr -> composer_host -> allocator_host -> render_service
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
H=$P/work/boot-image/h7
cp "$H/h7_preinit_v115.c" "$H/h7_preinit_v116.c"
python3 - "$H/h7_preinit_v116.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

start = s.index('    /* single render_service launcher (auditor syscall probe + kmsg markers) */')
endmark = '        mlog("render probe pid", pid);\n    }\n'
end = s.index(endmark, start) + len(endmark)

newblock = r'''    /* v116: root-mode H7 service chain (samgr -> hdf -> composer -> allocator -> render) */
    {
        const char *svc_paths[5];
        i64 svc_delays[5];
        const char *svc_tags[5];
        svc_paths[0] = "/system/bin/samgr";            svc_delays[0] = 18000; svc_tags[0] = "samgr";
        svc_paths[1] = "/system/bin/hdf_devmgr";       svc_delays[1] = 20000; svc_tags[1] = "hdf";
        svc_paths[2] = "/vendor/bin/hdf_devhost";      svc_delays[2] = 22000; svc_tags[2] = "composer";
        svc_paths[3] = "/vendor/bin/hdf_devhost";      svc_delays[3] = 24000; svc_tags[3] = "allocator";
        svc_paths[4] = "/system/bin/render_service";   svc_delays[4] = 26000; svc_tags[4] = "render";
        for (int si = 0; si < 5; si++) {
            i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
            if (pid == 0) {
                /* open log before chroot (host path) */
                int lf = -1;
                {
                    char lp[96]; int k = 0;
                    const char *a = "/mnt/cache/h7-bringup/svc-";
                    for (int z = 0; a[z]; z++) lp[k++] = a[z];
                    for (int z = 0; svc_tags[si][z] && k < 88; z++) lp[k++] = svc_tags[si][z];
                    const char *b = ".log";
                    for (int z = 0; b[z]; z++) lp[k++] = b[z];
                    lp[k] = 0;
                    lf = open_wr(lp);
                }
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
                if (lf >= 0) { sys3(24, lf, 1, 0); sys3(24, lf, 2, 0); }
                char *av[9];
                av[0] = (char *)svc_paths[si];
                av[1] = 0;
                if (si == 2) {
                    av[1] = (char *)"-i"; av[2] = (char *)"12";
                    av[3] = (char *)"-n"; av[4] = (char *)"composer_host";
                    av[5] = (char *)"-p"; av[6] = (char *)"-8";
                    av[7] = (char *)"-s"; av[8] = (char *)"2";
                } else if (si == 3) {
                    av[1] = (char *)"-i"; av[2] = (char *)"11";
                    av[3] = (char *)"-n"; av[4] = (char *)"allocator_host";
                }
                char *ev[4];
                ev[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
                ev[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
                ev[2] = (char *)"HOME=/";
                ev[3] = 0;
                sys3(SYS_execve, (i64)svc_paths[si], (i64)av, (i64)ev);
                sys1(SYS_exit, 0);
            }
            mlog(svc_tags[si], pid);
        }
    }
'''
s = s[:start] + newblock + s[end:]
p.write_text(s)
print("v116 written")
PY
grep -n 'root-mode H7 service chain\|svc_paths\[4\]' "$H/h7_preinit_v116.c" | head

cd "$P"
bash work/harness-v2/tools/build_probe_image.sh --tag ds128 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v116.c 2>&1 | tail -4

#!/bin/bash
# v118 = v116 (symlink fix) with the service chain replaced by:
#   samgr @15s + ptrace tracer on hdf_devmgr @18s (diagnose its immediate exit)
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
H=$P/work/boot-image/h7
cp "$P/work/lead-analysis/ptrace_block2.h" "$H/ptrace_block.h"
cp "$H/h7_preinit_v116.c" "$H/h7_preinit_v118.c"
python3 - "$H/h7_preinit_v118.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# include tracer after mlog() end (copy_file/status_log not needed here)
anchor = 'static void mlog(const char *tag, i64 val)'
i = s.index(anchor)
j = s.index('\n}\n', i) + 3
s = s[:j] + '\n#include "ptrace_block.h"\n' + s[j:]

# replace the 5-service chain block with samgr + ptrace(hdf_devmgr)
start = s.index('    /* v116: root-mode H7 service chain (samgr -> hdf -> composer -> allocator -> render) */')
# find end: the block ends before the next top-level comment or known marker; use the
# marker of the following block ("/* task-26" absent) -> find next "\n    {\n" after svc loop end
end = s.index('    /* chroot and exec the H7 second-stage init as PID1 */', start)
newblock = r'''    /* v118: samgr + ptrace-traced hdf_devmgr */
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            i64 slept = 0;
            while (slept < 15000) {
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
            sys3(SYS_unlinkat, AT_FDCWD, (i64)"/dev/binder", 0);
            sys3(SYS_symlinkat, (i64)"binderfs/binder", AT_FDCWD, (i64)"/dev/binder");
            char *av[2];
            av[0] = (char *)"/system/bin/samgr";
            av[1] = 0;
            char *ev[3];
            ev[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
            ev[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
            ev[2] = 0;
            sys3(SYS_execve, (i64)"/system/bin/samgr", (i64)av, (i64)ev);
            sys1(SYS_exit, 0);
        }
        mlog("samgr pid", pid);
    }
    ptrace_launch();

'''
s = s[:start] + newblock + s[end:]
p.write_text(s)
print("v118 written")
PY
grep -n 'ptrace_block.h\|ptrace_launch();' "$H/h7_preinit_v118.c" | head

cd "$P"
bash work/harness-v2/tools/build_probe_image.sh --tag ds130 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v118.c 2>&1 | tail -4

#!/bin/bash
# v60: v59 + delayed H7-side `param` helper children:
#   - set persist.init.bootevent.enable=true   (enable init bootevent watchers)
#   - set bootevent.boot.completed=true        (the "boot finished" event)
# to see whether H7 init's trigger queue then executes the boot-service jobs.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v59.c" "$H/h7_preinit_v60.c"
python3 - "$H/h7_preinit_v60.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# helper: run an H7 binary after a delay with stdout/stderr captured
anchor = 'static void run_probe(const char *bin, const char *log_path, i64 delay_ms) {'
if anchor not in s:
    anchor = 'static void logger_child(const char *km_path, const char *snap_path) {'
helper = '''/* after delay: chroot /usr and exec an H7 tool, capturing stdout/stderr */
static void run_h7_tool(const char *bin, char *const argv[], i64 delay_ms, const char *log_path) {
    i64 slept = 0;
    while (slept < delay_ms) {
        struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
        ts.tv_sec = 0; ts.tv_nsec = 100 * 1000 * 1000;
        sys3(SYS_nanosleep, (i64)&ts, 0, 0);
        slept += 100;
    }
    int fd = open_wr(log_path);
    if (fd < 0) return;
    sys1(SYS_chroot, (i64)"/usr");
    sys1(SYS_chdir, (i64)"/");
    sys3(24 /*dup3*/, fd, 1, 0);
    sys3(24, fd, 2, 0);
    char *envp[4];
    envp[0] = (char *)"PATH=/system/bin:/bin";
    envp[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
    envp[2] = (char *)"HOME=/";
    envp[3] = 0;
    sys3(221 /*execve*/, (i64)bin, (i64)argv, (i64)envp);
    sys1(SYS_exit, 0);
}

'''
s = s.replace(anchor, helper + anchor, 1)

# spawn param helpers next to the other children (before logger child)
anchor2 = '    /* logger child */'
assert anchor2 in s
spawn = '''    /* H7-side parameter helpers (probe init trigger machinery) */
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            char *av[5];
            av[0] = (char *)"/system/bin/param";
            av[1] = (char *)"set";
            av[2] = (char *)"persist.init.bootevent.enable";
            av[3] = (char *)"true";
            av[4] = 0;
            run_h7_tool("/system/bin/param", av, 22000, "/mnt/cache/h7-bringup/param-bootevent.log");
            sys1(SYS_exit, 0);
        }
        mlog("param helper 1 pid", pid);
    }
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            char *av[5];
            av[0] = (char *)"/system/bin/param";
            av[1] = (char *)"set";
            av[2] = (char *)"bootevent.boot.completed";
            av[3] = (char *)"true";
            av[4] = 0;
            run_h7_tool("/system/bin/param", av, 30000, "/mnt/cache/h7-bringup/param-completed.log");
            sys1(SYS_exit, 0);
        }
        mlog("param helper 2 pid", pid);
    }

''' + anchor2
s = s.replace(anchor2, spawn, 1)
p.write_text(s)
print("v60 written")
PY
grep -n 'param helper\|run_h7_tool' "$H/h7_preinit_v60.c" | head

#!/bin/bash
# v37: + more /dev nodes, + service probe (run hilogd/samgr manually, capture stderr).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v36.c" "$H/h7_preinit_v37.c"
python3 - "$H/h7_preinit_v37.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# ---- extra fake /dev nodes: extend the mknod list ----
anchor = '''            "/usr/dev/hicrypto",
            "/usr/dev/nve0",'''
assert anchor in s
s = s.replace(anchor, '''            "/usr/dev/urandom",
            "/usr/dev/random",
            "/usr/dev/null",
            "/usr/dev/zero",
            "/usr/dev/full",
            "/usr/dev/tty",
            "/usr/dev/ptmx",
            "/usr/dev/console",
            "/usr/dev/binder",
            "/usr/dev/hicrypto",
            "/usr/dev/nve0",''', 1)

# ---- service probe helper (insert before _start) ----
anchor2 = 'void _start(void) {'
probe = '''/* run an H7 service binary by hand and capture its stdout/stderr so we can
 * see why it dies (missing libs / devices / params). */
static void run_probe(const char *bin, const char *log_path, i64 delay_ms) {
    /* sleep in small chunks */
    i64 slept = 0;
    while (slept < delay_ms) {
        struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
        ts.tv_sec = 0; ts.tv_nsec = 50 * 1000 * 1000;
        sys2(SYS_nanosleep, (i64)&ts, 0);
        slept += 50;
    }
    int fd = open_wr(log_path);
    if (fd < 0) return;
    const char *hdr = "=== probe: ";
    sys3(SYS_write, fd, (i64)hdr, slen(hdr));
    sys3(SYS_write, fd, (i64)bin, slen(bin));
    sys3(SYS_write, fd, (i64)"\\n", 1);
    i64 cr = sys1(SYS_chroot, (i64)"/usr");
    sys1(SYS_chdir, (i64)"/");
    sys3(SYS_write, fd, (i64)"chroot=", 7);
    char nb[24]; int ni = 0; i64 q = cr < 0 ? -cr : cr;
    if (q == 0) nb[ni++] = '0';
    while (q > 0) { nb[ni++] = '0' + (q % 10); q /= 10; }
    while (ni > 0) sys3(SYS_write, fd, (i64)(nb + --ni), 1);
    sys3(SYS_write, fd, (i64)"\\n", 1);
    /* stdout + stderr -> log */
    /* dup2 via dup3 */
    sys3(24 /*SYS_dup3*/, fd, 1, 0);
    sys3(24, fd, 2, 0);
    char *argv[2];
    argv[0] = (char *)bin;
    argv[1] = 0;
    char *envp[6];
    envp[0] = (char *)"PATH=/system/bin:/bin:/usr/bin";
    envp[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/vendor/lib64:/system/lib:/vendor/lib";
    envp[2] = (char *)"HOME=/";
    envp[3] = (char *)"TMPDIR=/tmp";
    envp[4] = (char *)"MALLOC_CHECK_=0";
    envp[5] = 0;
    i64 er = sys3(221 /*SYS_execve*/, (i64)bin, (i64)argv, (i64)envp);
    const char *fail = "execve failed, ret=";
    sys3(SYS_write, fd, (i64)fail, slen(fail));
    char eb[24]; int ei = 0; i64 eq = er < 0 ? -er : er;
    if (eq == 0) eb[ei++] = '0';
    while (eq > 0) { eb[ei++] = '0' + (eq % 10); eq /= 10; }
    while (ei > 0) sys3(SYS_write, fd, (i64)(eb + --ei), 1);
    sys3(SYS_write, fd, (i64)"\\n", 1);
    sys1(SYS_exit, 0);
}

'''
s = s.replace(anchor2, probe + anchor2, 1)

# spawn probes before chroot/exec: hilogd at ~12s, samgr at ~14s
anchor3 = '    patch_init_cfg();'
assert anchor3 in s
s = s.replace(anchor3, '''    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) { run_probe("/system/bin/hilogd", "/mnt/cache/h7-bringup/svc-probe-hilogd.log", 12000); sys1(SYS_exit, 0); }
        mlog("probe hilogd pid", pid);
    }
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) { run_probe("/system/bin/samgr", "/mnt/cache/h7-bringup/svc-probe-samgr.log", 14000); sys1(SYS_exit, 0); }
        mlog("probe samgr pid", pid);
    }
''' + anchor3, 1)
p.write_text(s)
print("v37 written")
PY
grep -n 'run_probe\|probe hilogd\|urandom' "$H/h7_preinit_v37.c" | head

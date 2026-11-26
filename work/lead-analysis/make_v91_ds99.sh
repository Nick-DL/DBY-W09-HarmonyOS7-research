#!/bin/bash
# v91 = v88 + raw_syscalls tracing (child-side setup right before exec) + trace_pipe dumper.
# Goal: capture render_service's last syscalls before the AP_S_PANIC reset.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v88.c" "$H/h7_preinit_v91.c"
python3 - "$H/h7_preinit_v91.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) top-level helper: write string to file via raw syscalls
anchor = 'static void mlog(const char *tag, i64 val)'
i = s.index(anchor)
j = s.index('\n}\n', i) + 3
helper = r'''
/* --- raw-syscall helpers for the raw_syscalls ftrace probe (v91) --- */
static int fw_open(const char *path, int flags)
{
    return (int)sys4(SYS_openat, AT_FDCWD, (i64)path, flags, 0);
}
static int fw_put(const char *path, const char *val)
{
    int f = fw_open(path, O_WRONLY);
    if (f < 0) return -1;
    int n = 0; while (val[n]) n++;
    sys3(SYS_write, f, (i64)val, n);
    sys1(SYS_close, f);
    return 0;
}
static void fw_mount_tracefs(void)
{
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/sys/kernel/debug", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/sys/kernel/tracing", 0755);
    sys6(SYS_mount, (i64)"debugfs", (i64)"/sys/kernel/debug", (i64)"debugfs", 0, 0, 0);
    sys6(SYS_mount, (i64)"tracefs", (i64)"/sys/kernel/tracing", (i64)"tracefs", 0, 0, 0);
}
'''
s = s[:j] + helper + s[j:]

# 2) dumper child: append trace_pipe to /cache/h7-bringup/rawtrace.txt (fsync each write)
anchor2 = '    /* single render_service launcher (auditor syscall probe + kmsg markers) */'
assert anchor2 in s
dumper = r'''    /* raw_syscalls trace_pipe dumper: append to /cache (fsync each write) */
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            static char rbuf[65536];
            int tf = -1;
            for (;;) {
                struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                if (tf < 0) {
                    fw_mount_tracefs();
                    tf = fw_open("/sys/kernel/debug/tracing/trace_pipe", O_RDONLY | 04000 /*O_NONBLOCK*/);
                    if (tf < 0) tf = fw_open("/sys/kernel/tracing/trace_pipe", O_RDONLY | 04000);
                }
                if (tf >= 0) {
                    i64 n = sys3(SYS_read, tf, (i64)rbuf, 60000);
                    if (n > 0) {
                        int of = fw_open("/mnt/cache/h7-bringup/rawtrace.txt", 0x641 /*WRONLY|CREAT|APPEND*/);
                        if (of >= 0) {
                            i64 off = 0;
                            while (off < n) {
                                i64 w = sys3(SYS_write, of, (i64)(rbuf + off), n - off);
                                if (w <= 0) break;
                                off += w;
                            }
                            sys1(82 /*fsync*/, of);
                            sys1(SYS_close, of);
                        }
                    }
                }
                ts.tv_sec = 0; ts.tv_nsec = 300 * 1000 * 1000;
                sys3(SYS_nanosleep, (i64)&ts, 0, 0);
            }
            sys1(SYS_exit, 0);
        }
        mlog("rawtrace dumper pid", pid);
    }
''' + anchor2
s = s.replace(anchor2, dumper, 1)

# 3) in render child: configure raw_syscalls tracing just before exec
anchor3 = '''            char *av[2];
            av[0] = (char *)"/system/bin/render_service";'''
assert anchor3 in s
setup = r'''            /* configure raw_syscalls ftrace right before exec */
            {
                fw_mount_tracefs();
                const char *bases[2];
                bases[0] = "/sys/kernel/debug/tracing";
                bases[1] = "/sys/kernel/tracing";
                const char *base = bases[0];
                char pb[200];
                int bi = 0;
                for (; bi < 2; bi++) {
                    int l = (int)slen(bases[bi]);
                    for (int k = 0; k < l; k++) pb[k] = bases[bi][k];
                    pb[l] = 0;
                    int f = fw_open(pb, O_RDONLY);
                    if (f >= 0) { sys1(SYS_close, f); base = bases[bi]; break; }
                }
                int bl = (int)slen(base);
                for (int k = 0; k < bl; k++) pb[k] = base[k];
                /* buffer */
                {
                    const char *t = "/buffer_size_kb";
                    for (int k = 0; t[k]; k++) pb[bl + k] = t[k];
                    pb[bl + 14] = 0;
                    fw_put(pb, "8192");
                }
                /* clear trace */
                {
                    const char *t = "/trace";
                    for (int k = 0; t[k]; k++) pb[bl + k] = t[k];
                    pb[bl + 6] = 0;
                    int f = fw_open(pb, O_WRONLY | 01000 /*O_TRUNC*/);
                    if (f >= 0) sys1(SYS_close, f);
                }
                /* set_event_pid = self */
                {
                    const char *t = "/set_event_pid";
                    for (int k = 0; t[k]; k++) pb[bl + k] = t[k];
                    pb[bl + 14] = 0;
                    i64 self = sys1(178 /*gettid*/, 0);
                    char nb[24]; int n = (int)fb_u2s(nb, self);
                    (void)n;
                    fw_put(pb, nb);
                }
                /* enable raw_syscalls sys_enter/sys_exit */
                {
                    const char *t = "/events/raw_syscalls/sys_enter/enable";
                    for (int k = 0; t[k]; k++) pb[bl + k] = t[k];
                    pb[bl + 39] = 0;
                    fw_put(pb, "1");
                }
                {
                    const char *t = "/events/raw_syscalls/sys_exit/enable";
                    for (int k = 0; t[k]; k++) pb[bl + k] = t[k];
                    pb[bl + 38] = 0;
                    fw_put(pb, "1");
                }
                {
                    const char *t = "/tracing_on";
                    for (int k = 0; t[k]; k++) pb[bl + k] = t[k];
                    pb[bl + 11] = 0;
                    fw_put(pb, "1");
                }
            }
            char *av[2];
            av[0] = (char *)"/system/bin/render_service";'''
s = s.replace(anchor3, setup, 1)
p.write_text(s)
print("v91 written")
PY
grep -n 'rawtrace dumper pid\|raw_syscalls/sys_enter/enable\|fw_put' "$H/h7_preinit_v91.c" | head

cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
bash work/harness-v2/tools/build_probe_image.sh --tag ds99 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v91.c 2>&1 | tail -4

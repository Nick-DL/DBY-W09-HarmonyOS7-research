#!/bin/bash
set -eu
BI=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image
cp "$BI/h7/h7_preinit_v23.c" "$BI/h7/h7_preinit_v24.c"
python3 - "$BI/h7/h7_preinit_v24.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# add small helpers before logger_child
anchor = 'static void logger_child(const char *km_path, const char *snap_path) {'
assert anchor in s
helpers = '''/* v24 helpers: tiny /proc readers for the process snapshot */
static i64 read_path(const char *path, char *buf, i64 cap) {
    int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)path, O_RDONLY, 0, 0, 0);
    if (fd < 0) return -1;
    i64 n = sys3(SYS_read, fd, (i64)buf, cap);
    sys1(SYS_close, fd);
    return n;
}
static void write_cstr(int fd, const char *s) {
    if (fd >= 0 && s) sys3(SYS_write, fd, (i64)s, slen(s));
}
static void write_int(int fd, i64 v) {
    char t[24]; int n = 0;
    if (v < 0) v = 0;
    if (v == 0) t[n++] = '0';
    while (v > 0) { t[n++] = '0' + (v % 10); v /= 10; }
    char o[24];
    for (int i = 0; i < n; i++) o[i] = t[n - 1 - i];
    if (fd >= 0) sys3(SYS_write, fd, (i64)o, n);
}
static void dump_pid(int snap, i64 pid) {
    char path[96]; int pi = 0;
    const char *pre = "/proc/"; while (*pre) path[pi++] = *pre++;
    char num[16]; int ni = 0; i64 q = pid;
    while (q > 0) { num[ni++] = '0' + (q % 10); q /= 10; }
    while (ni > 0) path[pi++] = num[--ni];
    int base = pi;
    const char *sufs[3] = {"/comm", "/cmdline", "/stat"};
    char b[512];
    for (int k = 0; k < 3; k++) {
        int sl = base; const char *suf = sufs[k];
        while (*suf) path[sl++] = *suf++;
        path[sl] = 0;
        i64 n = read_path(path, b, 500);
        write_cstr(snap, (k == 0) ? "  PID " : (k == 1) ? "   cmd=" : "   stat=");
        if (n > 0) {
            if (k == 1) { for (i64 i = 0; i < n && i < 200; i++) if (b[i] == 0) b[i] = ' '; }
            if (k == 2) n = n > 160 ? 160 : n;
            sys3(SYS_write, snap, (i64)b, n);
        } else write_cstr(snap, "<gone>");
        write_cstr(snap, "\\n");
        path[base] = 0;
    }
}
'''
s = s.replace(anchor, helpers + anchor, 1)

# replace the "process list skipped" block with children scan
old = '''            /* process list skipped in this build (getdents variant crashed the
             * logger); simple /proc/loadavg snapshot instead */
            {
                int lf2 = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/proc/loadavg", O_RDONLY, 0, 0, 0);
                sys3(SYS_write, snap, (i64)"=== LOADAVG ===\\n", 16);
                if (lf2 >= 0) {
                    char lb[128]; i64 ln = sys3(SYS_read, lf2, (i64)lb, 127);
                    if (ln > 0) sys3(SYS_write, snap, (i64)lb, ln);
                    sys1(SYS_close, lf2);
                }
                sys3(SYS_write, snap, (i64)"\\n", 1);
            }'''
assert old in s, "old block not found"
new = '''            /* v24: init's direct children (services) + their comm/cmdline/state */
            if ((elapsed_ms % 8000) == 0 && snap >= 0) {
                char cb[1024];
                i64 cn = read_path("/proc/1/task/1/children", cb, 1023);
                write_cstr(snap, "=== CHILDREN ===\\n");
                if (cn > 0) {
                    cn = cn > 900 ? 900 : cn;
                    sys3(SYS_write, snap, (i64)cb, cn);
                    write_cstr(snap, "\\n");
                    i64 idx = 0;
                    while (idx < cn) {
                        while (idx < cn && (cb[idx] < '0' || cb[idx] > '9')) idx++;
                        if (idx >= cn) break;
                        i64 pid = 0;
                        while (idx < cn && cb[idx] >= '0' && cb[idx] <= '9') {
                            pid = pid * 10 + (cb[idx] - '0');
                            idx++;
                            if (pid > 99999) break;
                        }
                        if (pid > 0 && pid < 100000) dump_pid(snap, pid);
                    }
                } else write_cstr(snap, " <no children>\\n");
                write_cstr(snap, "=== LOADAVG ===\\n");
                char lb[128];
                i64 ln = read_path("/proc/loadavg", lb, 127);
                if (ln > 0) sys3(SYS_write, snap, (i64)lb, ln);
                write_cstr(snap, "\\n");
            }'''
s = s.replace(old, new, 1)
p.write_text(s)
print("v24 written")
PY
grep -n 'CHILDREN\|dump_pid' "$BI/h7/h7_preinit_v24.c" | head

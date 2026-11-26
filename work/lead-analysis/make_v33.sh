#!/bin/bash
# v33 = v32 - DRM debug spam + fake hilog socket (restored) + child kernel stack dumps.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v32.c" "$H/h7_preinit_v33.c"
python3 - "$H/h7_preinit_v33.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) silent DRM debug (keep printk high for SDE errors, no drm debug flood)
s = s.replace('if (df >= 0) { sys3(SYS_write, df, (i64)"0x1f", 4); sys1(SYS_close, df); }',
              'if (df >= 0) { sys3(SYS_write, df, (i64)"0x0", 3); sys1(SYS_close, df); }')

# 2) restore fake hilog socket bind (capture HiLog again)
old = '''    /* v27: do NOT bind a fake hilog socket: the real H7 hilogd must own
     * /dev/unix/socket/hilogInput; its logs then land under /data/log. */
    int sock = -1, dumpfd = -1, txtfd = -1;
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/unix", 0777);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/unix/socket", 0777);
    mlog("hilog fake socket disabled", 1);'''
assert old in s
new = '''    /* fake hilog socket inside the new root (capture init HiLog) */
    int sock = -1, dumpfd = -1, txtfd = -1;
    {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/unix", 0777);
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/unix/socket", 0777);
        struct sockaddr_un {
            unsigned short sun_family;
            char sun_path[108];
        } sa;
        for (int i = 0; i < (int)sizeof(sa); i++) ((char *)&sa)[i] = 0;
        sa.sun_family = AF_UNIX;
        const char *p2 = "/usr/dev/unix/socket/hilogInput";
        int j = 0; while (p2[j]) { sa.sun_path[j] = p2[j]; j++; }
        sock = (int)sys3(SYS_socket, AF_UNIX, SOCK_DGRAM, 0);
        mlog("hilog socket fd", sock);
        if (sock >= 0) {
            int rcvbuf = 1 << 20;
            sys6(SYS_setsockopt, sock, SOL_SOCKET, SO_RCVBUF, (i64)&rcvbuf, 4, 0);
            sys3(SYS_unlinkat, AT_FDCWD, (i64)p2, 0);
            i64 br = sys3(SYS_bind, sock, (i64)&sa, sizeof(sa));
            mlog("hilog bind", br);
            sys4(SYS_fchmodat, AT_FDCWD, (i64)p2, 0222, 0);
            dumpfd = open_wr("/mnt/cache/h7-bringup/hilog.bin");
            txtfd = open_wr("/mnt/cache/h7-bringup/hilog.txt");
            mlog("hilog dump fd", dumpfd);
            mlog("hilog txt fd", txtfd);
        }
    }
    if (sock >= 0) {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) { hilog_catcher(sock, dumpfd, txtfd); sys1(SYS_exit, 0); }
        mlog("hilog catcher pid", pid);
        sys1(SYS_close, sock);
        if (dumpfd >= 0) sys1(SYS_close, dumpfd);
        if (txtfd >= 0) sys1(SYS_close, txtfd);
    }'''
s = s.replace(old, new, 1)

# 3) child stack dump helper before logger_child
anchor = 'static void logger_child(const char *km_path, const char *snap_path) {'
helper = '''static void dump_child_stacks(int snap) {
    if (snap < 0) return;
    char path[96];
    char b[768];
    write_cstr(snap, "=== CHILD_STACKS ===\\n");
    for (i64 pid = 2; pid <= 1200; pid++) {
        int pi = 0;
        const char *pre = "/proc/";
        while (*pre) path[pi++] = *pre++;
        char num[16]; int ni = 0; i64 q = pid;
        while (q > 0) { num[ni++] = '0' + (q % 10); q /= 10; }
        while (ni > 0) path[pi++] = num[--ni];
        const char *suf = "/stat";
        while (*suf) path[pi++] = *suf++;
        path[pi] = 0;
        i64 n = read_path(path, b, 500);
        if (n <= 0) continue;
        i64 l = 0, r = -1;
        for (i64 k = 0; k < n; k++) if (b[k] == '(') { l = k; break; }
        for (i64 k = n - 1; k > l; k--) if (b[k] == ')') { r = k; break; }
        if (l <= 0 || r <= l || r + 2 >= n) continue;
        char st = b[r + 2];
        i64 k2 = r + 3;
        i64 ppid = 0; int got = 0;
        while (k2 < n) {
            while (k2 < n && b[k2] == ' ') k2++;
            if (k2 >= n) break;
            i64 t0 = k2;
            while (k2 < n && b[k2] != ' ') k2++;
            i64 v = 0;
            for (i64 x = t0; x < k2; x++) if (b[x] >= '0' && b[x] <= '9') v = v * 10 + (b[x] - '0');
            ppid = v; got = 1;
            break;
        }
        if (!got || ppid != 1) continue;
        write_cstr(snap, "CH ");
        write_int(snap, pid);
        write_cstr(snap, " comm=");
        int ci = 0;
        for (i64 k = l + 1; k < r && ci < 24; k++) { char c = b[k]; if (c < 32 || c > 126) c = '?'; char cc[2] = {c, 0}; write_cstr(snap, cc); ci++; }
        write_cstr(snap, " state=");
        char sc[2] = {st, 0};
        write_cstr(snap, sc);
        if (st == 'Z') { write_cstr(snap, " (zombie)\\n"); continue; }
        /* wchan */
        {
            int wp = 0;
            const char *w1 = "/proc/";
            while (*w1) path[wp++] = *w1++;
            char num2[16]; int ni2 = 0; q = pid;
            while (q > 0) { num2[ni2++] = '0' + (q % 10); q /= 10; }
            while (ni2 > 0) path[wp++] = num2[--ni2];
            const char *w2 = "/wchan";
            while (*w2) path[wp++] = *w2++;
            path[wp] = 0;
            i64 wn = read_path(path, b, 120);
            write_cstr(snap, " wchan=");
            if (wn > 0) { sys3(SYS_write, snap, (i64)b, wn > 100 ? 100 : wn); }
            write_cstr(snap, "\\n");
        }
        /* kernel stack */
        {
            int sp = 0;
            const char *s1 = "/proc/";
            while (*s1) path[sp++] = *s1++;
            char num3[16]; int ni3 = 0; q = pid;
            while (q > 0) { num3[ni3++] = '0' + (q % 10); q /= 10; }
            while (ni3 > 0) path[sp++] = num3[--ni3];
            const char *s2 = "/stack";
            while (*s2) path[sp++] = *s2++;
            path[sp] = 0;
            i64 sn = read_path(path, b, 700);
            write_cstr(snap, " stack:");
            if (sn > 0) sys3(SYS_write, snap, (i64)b, sn > 600 ? 600 : sn);
            else write_cstr(snap, " <unreadable>");
            write_cstr(snap, "\\n");
        }
    }
}

'''
assert anchor in s
s = s.replace(anchor, helper + anchor, 1)

# 4) call child stack dump every 10s inside logger snapshot block
anchor2 = '''                write_cstr(snap, " TOTAL procs=");
                write_int(snap, total);
                write_cstr(snap, "\\n=== LOADAVG ===\\n");'''
assert anchor2 in s
s = s.replace(anchor2, '''                write_cstr(snap, " TOTAL procs=");
                write_int(snap, total);
                write_cstr(snap, "\\n=== LOADAVG ===\\n");''', 1)
# add after loadavg block: find the closing of that if-block with a unique tail
tail_anchor = '''                if (ln > 0) sys3(SYS_write, snap, (i64)lb, ln);
                write_cstr(snap, "\\n");
            }
            sys1(SYS_fsync, snap);'''
assert tail_anchor in s
s = s.replace(tail_anchor, '''                if (ln > 0) sys3(SYS_write, snap, (i64)lb, ln);
                write_cstr(snap, "\\n");
            }
            if ((elapsed_ms % 10000) == 0 && snap >= 0) dump_child_stacks(snap);
            sys1(SYS_fsync, snap);''', 1)
p.write_text(s)
print("v33 written")
PY
grep -n 'hilog catcher pid\|dump_child_stacks\|0x0", 3' "$H/h7_preinit_v33.c" | head

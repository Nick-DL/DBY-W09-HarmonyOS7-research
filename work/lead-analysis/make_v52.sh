#!/bin/bash
# v52: ds58-equivalent (v51) + a service-pruning child: after 13 s it keeps
# SIGKILLing the newly-started H7 services to find which one causes the 17.9s reset.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v51.c" "$H/h7_preinit_v52.c"
python3 - "$H/h7_preinit_v52.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# add syscall defines near others
anchor = '#define SYS_getdents64 61'
assert anchor in s
s = s.replace(anchor, anchor + '\n#define SYS_kill_k 129\n#define SIGKILL_k 9', 1)

# killer helper before _start
anchor2 = 'void _start(void) {'
helper = '''/* sleep_ms: small busy nanosleep wrapper */
static void sleep_ms_k(i64 ms) {
    struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
    ts.tv_sec = ms / 1000;
    ts.tv_nsec = (ms % 1000) * 1000000;
    sys3(SYS_nanosleep, (i64)&ts, 0, 0);
}

static int comm_target(const char *c) {
    const char *t[4];
    t[0] = "hilogd";
    t[1] = "hmos_cust_carri";
    t[2] = "watchdog_servic";
    t[3] = "OS_FFRT";
    for (int i = 0; i < 4; i++) {
        i64 k = 0;
        const char *q = t[i];
        while (q[k] && c[k] && q[k] == c[k]) k++;
        if (!q[k]) return 1;
    }
    return 0;
}

static void svc_killer(void) {
    sleep_s(13);
    int kfd2 = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", 1, 0, 0, 0);
    int kills = 0;
    for (;;) {
        int df = open_dir("/proc");
        if (df >= 0) {
            for (;;) {
                char db[2048];
                i64 n = sys3(SYS_getdents64, df, (i64)db, 2048);
                if (n <= 0) break;
                i64 off = 0;
                while (off < n) {
                    unsigned short reclen = (unsigned short)(((unsigned char)db[off + 16]) |
                                             ((unsigned short)((unsigned char)db[off + 17]) << 8));
                    if (reclen < 20) break;
                    const char *name = db + off + 19;
                    if (name[0] >= '1' && name[0] <= '9') {
                        i64 pid = 0, z = 0;
                        while (name[z] >= '0' && name[z] <= '9') { pid = pid * 10 + (name[z] - '0'); z++; }
                        char cp[64];
                        int c = 0;
                        const char *pre = "/proc/";
                        while (pre[c - 0] && c < 8) { cp[c] = pre[c]; c++; }
                        char nb[16]; int ni = 0;
                        const char *nn = name;
                        while (*nn >= '0' && *nn <= '9') nn++;
                        i64 q2 = pid;
                        char tmp[16]; int ti = 0;
                        if (q2 == 0) tmp[ti++] = '0';
                        while (q2 > 0) { tmp[ti++] = (char)('0' + (q2 % 10)); q2 /= 10; }
                        while (ti > 0) nb[ni++] = tmp[--ti];
                        int idx = c;
                        for (int x = 0; x < ni; x++) cp[idx++] = nb[x];
                        const char *suf = "/comm";
                        int y = 0;
                        while (suf[y]) cp[idx++] = suf[y++];
                        cp[idx] = 0;
                        int cf = open_rd(cp);
                        if (cf >= 0) {
                            char cb[32];
                            i64 r = sys3(SYS_read, cf, (i64)cb, 31);
                            sys1(SYS_close, cf);
                            if (r > 0) {
                                i64 m = 0;
                                while (m < r && cb[m] != '\\n') m++;
                                cb[m] = 0;
                                if (comm_target(cb)) {
                                    sys3(SYS_kill_k, pid, SIGKILL_k, 0);
                                    kills++;
                                    if (kfd2 >= 0 && kills <= 40) {
                                        char kb[96];
                                        int h = 0;
                                        const char *w = "H7KILL pid=";
                                        while (w[h]) { kb[h] = w[h]; h++; }
                                        i64 pp = pid;
                                        char t2[16]; int k2 = 0;
                                        if (pp == 0) t2[k2++] = '0';
                                        while (pp > 0) { t2[k2++] = (char)('0' + (pp % 10)); pp /= 10; }
                                        while (k2 > 0) kb[h++] = t2[--k2];
                                        kb[h++] = ' ';
                                        int ci = 0;
                                        while (cb[ci] && h < 90) kb[h++] = cb[ci++];
                                        kb[h++] = '\\n';
                                        sys3(SYS_write, kfd2, (i64)kb, h);
                                    }
                                }
                            }
                        }
                    }
                    off += reclen;
                }
            }
            sys1(SYS_close, df);
        }
        sleep_ms_k(200);
    }
}

'''
s = s.replace(anchor2, helper + anchor2, 1)

# spawn killer before logger child in _start
anchor3 = '    /* logger child */'
assert anchor3 in s
spawn = '''    /* service pruning child (reset-cause bisect) */
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) { svc_killer(); sys1(SYS_exit, 0); }
        mlog("svc killer pid", pid);
    }

''' + anchor3
s = s.replace(anchor3, spawn, 1)
p.write_text(s)
print("v52 written")
PY
grep -n 'svc_killer\|H7KILL\|svc killer pid' "$H/h7_preinit_v52.c" | head

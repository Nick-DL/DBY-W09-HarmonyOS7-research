#!/bin/bash
# Patch fb_screen.h: better log filter + H7 service/zombie status area (exit codes).
set -eu
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/fb_screen.h
python3 - "$F" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# ---------- 1) replace fb_kw (filter) ----------
old_kw_start = 'static int fb_kw(const char *s) {'
old_kw_end = 'static void fb_collect('
i = s.index(old_kw_start); j = s.index(old_kw_end, i)
new_kw = '''static int fb_kw(const char *s) {
    const char *inc[14] = {"[pid=", "Init]", "ERROR", "[H7MLOG]", "H7DS", "kickdog",
                           "bootfail", "Service", "service", "wait for file",
                           "Exec cmd", "SELINUX", "sub init", "Access file"};
    const char *exc[16] = {"kworker/", "FG_", "power_vote", "PMIC", "fg_", "batt",
                           "charger", "usb_", "WB:", "ALG:", "cap_learning", "SMB",
                           "cpufreq", "msm_thermal", "cpuidle", "devfreq"};
    for (int k = 0; k < 16; k++) {
        const char *kw = exc[k];
        for (const char *q = s; *q; q++) {
            const char *a = q; const char *b = kw;
            while (*a && *b && *a == *b) { a++; b++; }
            if (!*b) return 0;
        }
    }
    for (int k = 0; k < 14; k++) {
        const char *kw = inc[k];
        for (const char *q = s; *q; q++) {
            const char *a = q; const char *b = kw;
            while (*a && *b && *a == *b) { a++; b++; }
            if (!*b) return 1;
        }
    }
    return 0;
}

'''
s = s[:i] + new_kw + s[j:]

# ---------- 2) insert proc summary code before "/* ---------------- render one frame" ----------
anchor = '/* ---------------- render one frame ---------------- */'
idx = s.index(anchor)
proc_code = '''/* ---------------- H7 process summary (services / zombies) ---------------- */
struct fb_ps {
    int total;
    int alive;
    int zchild;
    char alist[96];
    char zlist[160];
    char pid1[48];       /* state + wchan */
};

static int fb_comm_known(const char *comm) {
    const char *known[12] = {"ueventd", "watchdog_servic", "hilogd", "samgr",
                             "foundation", "render_service", "bootanimation",
                             "appspawn", "hdf_devmgr", "storage_daemon",
                             "composer_host", "lcd_host"};
    for (int k = 0; k < 12; k++) {
        const char *kw = known[k];
        const char *a = comm; const char *b = kw;
        while (*a && *b && *a == *b) { a++; b++; }
        if (!*b) return 1;
    }
    return 0;
}

static void fb_scan_procs(struct fb_ps *ps) {
    char path[32];
    char b[512];
    ps->total = 0; ps->alive = 0; ps->zchild = 0;
    ps->alist[0] = 0; ps->zlist[0] = 0;
    int ai = 0, zi = 0;
    for (i64 pid = 1; pid <= 1200; pid++) {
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
        ps->total++;
        i64 l = 0, r = -1;
        for (i64 k = 0; k < n; k++) if (b[k] == '(') { l = k; break; }
        for (i64 k = n - 1; k > l; k--) if (b[k] == ')') { r = k; break; }
        if (l <= 0 || r <= l || r + 2 >= n) continue;
        char st = b[r + 2];
        /* collect comm */
        char comm[24]; int ci = 0;
        for (i64 k = l + 1; k < r && ci < 23; k++) comm[ci++] = b[k];
        comm[ci] = 0;
        /* tokenize after ')': token0=state(field3), token1=ppid(field4), ... token49=field52(exit_code) */
        i64 k2 = r + 3;
        i64 tokidx = 0;
        i64 ppid = 0, exit_code = 0;
        while (k2 < n) {
            while (k2 < n && b[k2] == ' ') k2++;
            if (k2 >= n) break;
            i64 tstart = k2;
            while (k2 < n && b[k2] != ' ') k2++;
            if (tokidx == 1) {
                i64 v = 0; int got = 0;
                for (i64 x = tstart; x < k2; x++) {
                    if (b[x] >= '0' && b[x] <= '9') { v = v * 10 + (b[x] - '0'); got = 1; }
                    else if (got) break;
                }
                ppid = v;
            }
            if (tokidx == 49) {
                i64 v = 0; int neg = 0; int got = 0;
                for (i64 x = tstart; x < k2; x++) {
                    if (b[x] == '-' && !got) { neg = 1; continue; }
                    if (b[x] >= '0' && b[x] <= '9') { v = v * 10 + (b[x] - '0'); got = 1; }
                    else break;
                }
                exit_code = neg ? -v : v;
            }
            tokidx++;
            if (tokidx > 49) break;
        }
        if (st != 'Z' && fb_comm_known(comm)) {
            ps->alive++;
            if (ai < 88) {
                i64 cl = 0; while (comm[cl]) cl++;
                if (ai + cl + 2 < 92) {
                    for (i64 k = 0; k < cl; k++) ps->alist[ai++] = comm[k];
                    ps->alist[ai++] = ',';
                    ps->alist[ai] = 0;
                }
            }
        }
        if (st == 'Z' && ppid == 1) {
            ps->zchild++;
            if (zi < 150) {
                /* comm=code */
                i64 cl = 0; while (comm[cl]) cl++;
                if (zi + cl + 8 < 158) {
                    for (i64 k = 0; k < cl; k++) ps->zlist[zi++] = comm[k];
                    ps->zlist[zi++] = '=';
                    char num2[12]; int nn = 0; i64 v2 = exit_code < 0 ? -exit_code : exit_code;
                    if (v2 == 0) num2[nn++] = '0';
                    while (v2 > 0) { num2[nn++] = '0' + (v2 % 10); v2 /= 10; }
                    while (nn > 0) ps->zlist[zi++] = num2[--nn];
                    ps->zlist[zi++] = ' ';
                    ps->zlist[zi] = 0;
                }
            }
        }
    }
    /* pid1 state + wchan */
    {
        char wbuf[64];
        i64 wn = read_path("/proc/1/wchan", wbuf, 63);
        if (wn > 0) { wbuf[wn] = 0; } else { wbuf[0] = 0; }
        char sb[64]; i64 sn = read_path("/proc/1/stat", sb, 63);
        char st1 = '?';
        if (sn > 0) {
            for (i64 k = 0; k < sn; k++) if (sb[k] == ')') { if (k + 2 < sn) st1 = sb[k + 2]; break; }
        }
        int ii = 0;
        ps->pid1[ii++] = 'p'; ps->pid1[ii++] = '1'; ps->pid1[ii++] = '=';
        ps->pid1[ii++] = st1; ps->pid1[ii++] = ' '; ps->pid1[ii++] = '@';
        for (i64 k = 0; wbuf[k] && ii < 44; k++) ps->pid1[ii++] = wbuf[k];
        ps->pid1[ii] = 0;
    }
}

'''
s = s[:idx] + proc_code + s[idx:]

# ---------- 3) replace fb_render_frame with status-aware version ----------
old_rf_start = 'static void fb_render_frame(const struct fb_screen *s, int sec, const char *geo) {'
old_rf_end = '/* ---------------- main child ---------------- */'
i = s.index(old_rf_start); j = s.index(old_rf_end, i)
new_rf = '''static void fb_render_frame(const struct fb_screen *s, int sec, const char *geo,
                            const struct fb_ps *ps) {
    static char tailbuf[20000];
    i64 n = fb_read_tail(fb_kmsg_path, tailbuf, sizeof(tailbuf));
    fb_collect(tailbuf, n, 1);
    if (g_nlines < 10) fb_collect(tailbuf, n, 0);

    fb_fill(s, 0, 0, s->w, s->h, 0x000c1420);
    i64 line_h = 16 * s->scale + 4;
    i64 hdr_h = line_h * 2 + 12;
    fb_fill(s, 0, 0, s->w, hdr_h, 0x00103060);
    i64 y = 6;
    fb_text(s, 8, y, "HARMONYOS 7 PORT  DBY-W09  recovery initrd  LIVE BOOT LOG", 0x00ffffff);
    y += line_h;
    {
        char st[128]; int si = 0;
        const char *p1 = "t=";
        while (*p1) st[si++] = *p1++;
        char num[24]; int ni = fb_u2s(num, sec);
        for (int i = 0; i < ni; i++) st[si++] = num[i];
        const char *p2 = "s   ";
        while (*p2) st[si++] = *p2++;
        for (const char *g2 = geo; *g2; g2++) st[si++] = *g2;
        const char *p3 = "   log: h7-kmsg-ds.txt";
        while (*p3) st[si++] = *p3++;
        st[si] = 0;
        fb_text(s, 8, y, st, 0x00a0e0ff);
    }
    y += line_h + 6;

    /* status block (4 lines) */
    {
        i64 status_lines = 4;
        fb_fill(s, 0, y - 2, s->w, y + status_lines * line_h, 0x00142434);
        char line[160]; int li = 0;
        const char *a1 = "procs=";
        while (*a1) line[li++] = *a1++;
        li += fb_u2s(line + li, ps->total);
        const char *a2 = "  alive=";
        while (*a2) line[li++] = *a2++;
        li += fb_u2s(line + li, ps->alive);
        const char *a3 = "  initchildren_zombie=";
        while (*a3) line[li++] = *a3++;
        li += fb_u2s(line + li, ps->zchild);
        const char *a4 = "  ";
        while (*a4) line[li++] = *a4++;
        for (int i = 0; ps->pid1[i] && li < 150; i++) line[li++] = ps->pid1[i];
        line[li] = 0;
        fb_text(s, 8, y, line, 0x00ffe0a0);
        y += line_h;
        line[0] = 0; li = 0;
        const char *b1 = "alive: ";
        while (*b1) line[li++] = *b1++;
        for (int i = 0; ps->alist[i] && li < 150; i++) line[li++] = ps->alist[i];
        line[li] = 0;
        fb_text(s, 8, y, line, 0x0090ffb0);
        y += line_h;
        line[0] = 0; li = 0;
        const char *c1 = "zombie: ";
        while (*c1) line[li++] = *c1++;
        for (int i = 0; ps->zlist[i] && li < 150; i++) line[li++] = ps->zlist[i];
        line[li] = 0;
        fb_text(s, 8, y, line, 0x00ffb0b0);
        y += line_h;
        y += 2;
    }

    i64 avail = (s->h - line_h - 6 - y) / line_h;
    if (avail > 60) avail = 60;
    for (int i = 0; i < g_nlines; i++) {
        if (i >= avail) break;
        unsigned int color = fb_kw(g_lines[i]) ? 0x00ffffff : 0x00c8c8c8;
        fb_text(s, 8, y, g_lines[i], color);
        y += line_h;
    }
    {
        i64 fy = s->h - line_h - 6;
        fb_fill(s, 0, fy - 6, s->w, s->h, 0x00103060);
        fb_text(s, 8, fy, "H7 bringup screen log  |  recovery initrd  |  /cache/h7-bringup/",
                0x00a0e0ff);
    }
}

'''
s = s[:i] + new_rf + s[j:]

# ---------- 4) update child loop ----------
old_loop = '''    int sec = 0;
    for (;;) {
        struct fb_screen cur;
        cur.mem = use_drm ? drm.mem[drm.next] : s.mem;
        cur.w = s.w; cur.h = s.h; cur.stride = s.stride; cur.bpp = s.bpp; cur.scale = s.scale;
        fb_render_frame(&cur, sec, geo);'''
new_loop = '''    int sec = 0;
    struct fb_ps ps;
    for (i64 k = 0; k < (i64)sizeof(ps); k++) ((char *)&ps)[k] = 0;
    for (;;) {
        if (sec == 0 || (sec % 5) == 0) fb_scan_procs(&ps);
        struct fb_screen cur;
        cur.mem = use_drm ? drm.mem[drm.next] : s.mem;
        cur.w = s.w; cur.h = s.h; cur.stride = s.stride; cur.bpp = s.bpp; cur.scale = s.scale;
        fb_render_frame(&cur, sec, geo, &ps);'''
assert old_loop in s
s = s.replace(old_loop, new_loop, 1)

p.write_text(s)
print("fb_screen.h status/filter patched")
PY
grep -n 'fb_scan_procs\|zombie: \|initchildren_zombie' "$F" | head

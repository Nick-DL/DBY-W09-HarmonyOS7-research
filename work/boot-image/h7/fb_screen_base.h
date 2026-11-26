/* fb base helpers: drawing primitives + log tail collection + PPM dump */
static unsigned int fb_rd32(const char *b, i64 off) {
    const unsigned char *p = (const unsigned char *)b + off;
    return (unsigned int)p[0] | ((unsigned int)p[1] << 8) |
           ((unsigned int)p[2] << 16) | ((unsigned int)p[3] << 24);
}
static void fb_wr32(char *base, i64 off, unsigned int v) {
    unsigned char *p = (unsigned char *)base + off;
    p[0] = (unsigned char)(v & 0xff);
    p[1] = (unsigned char)((v >> 8) & 0xff);
    p[2] = (unsigned char)((v >> 16) & 0xff);
    p[3] = (unsigned char)((v >> 24) & 0xff);
}
static i64 fb_read_tail(const char *path, char *buf, i64 cap) {
    int fd = open_rd(path);
    if (fd < 0) return 0;
    i64 sz = sys3(SYS_lseek, fd, 0, SEEK_END);
    if (sz < 0) { sys1(SYS_close, fd); return 0; }
    i64 start = sz > cap - 1 ? sz - (cap - 1) : 0;
    sys3(SYS_lseek, fd, start, SEEK_SET);
    i64 n = sys3(SYS_read, fd, (i64)buf, cap - 1);
    sys1(SYS_close, fd);
    if (n < 0) n = 0;
    buf[n] = 0;
    return n;
}
static void fb_sysfs_write(const char *path, const char *val) {
    int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)path, 1, 0, 0, 0);
    if (fd < 0) return;
    i64 n = 0;
    while (val[n]) n++;
    sys3(SYS_write, fd, (i64)val, n);
    sys1(SYS_close, fd);
}

#define FB_MAXLINES 46
#define FB_LINECHARS 118
static char g_lines[FB_MAXLINES][FB_LINECHARS + 1];
static int g_nlines = 0;

static int fb_kw(const char *s) {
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

static void fb_collect(char *buf, i64 n, int filter) {
    char tmp[FB_MAXLINES][FB_LINECHARS + 1];
    int used = 0;
    i64 i = n;
    while (i > 0 && used < FB_MAXLINES) {
        i64 end = i;
        while (i > 0 && buf[i - 1] != '\n') i--;
        i64 start = i;
        if (end > start) {
            char *l = buf + start;
            i64 len = end - start;
            if (len > 0 && l[len - 1] == '\r') len--;
            if (!filter || fb_kw(l)) {
                if (len > FB_LINECHARS) { l += len - FB_LINECHARS; len = FB_LINECHARS; }
                for (i64 k = 0; k < len; k++) {
                    char c = l[k];
                    tmp[used][k] = (c >= 32 && c < 127) ? c : ' ';
                }
                tmp[used][len] = 0;
                used++;
            }
        }
        if (i > 0) i--;
    }
    for (int a = 0; a < used; a++)
        for (int k = 0; k <= FB_LINECHARS; k++) g_lines[a][k] = tmp[used - 1 - a][k];
    g_nlines = used;
}

struct fb_screen {
    char *mem;
    i64 w, h, stride, bpp;
    int scale;
};

static void fb_fill(const struct fb_screen *s, i64 x0, i64 y0, i64 x1, i64 y1, unsigned int color) {
    if (x0 < 0) x0 = 0;
    if (y0 < 0) y0 = 0;
    if (x1 > s->w) x1 = s->w;
    if (y1 > s->h) y1 = s->h;
    for (i64 y = y0; y < y1; y++) {
        char *row = s->mem + y * s->stride;
        for (i64 x = x0; x < x1; x++) fb_wr32(row, x * 4, color);
    }
}

static void fb_char(const struct fb_screen *s, i64 x, i64 y, char c, unsigned int color) {
    if (c < 32 || c > 126) c = ' ';
    const unsigned char *g = font8x16[(int)c - 32];
    int sc = s->scale;
    for (int gy = 0; gy < 16; gy++) {
        unsigned char bits = g[gy];
        if (!bits) continue;
        for (int gx = 0; gx < 8; gx++) {
            if (!(bits & (0x80 >> gx))) continue;
            for (int sy = 0; sy < sc; sy++) {
                i64 py = y + gy * sc + sy;
                if (py < 0 || py >= s->h) continue;
                char *row = s->mem + py * s->stride;
                for (int sx = 0; sx < sc; sx++) {
                    i64 px = x + gx * sc + sx;
                    if (px < 0 || px >= s->w) continue;
                    fb_wr32(row, px * 4, color);
                }
            }
        }
    }
}

static void fb_text(const struct fb_screen *s, i64 x, i64 y, const char *txt, unsigned int color) {
    i64 cx = x;
    for (const char *p = txt; *p; p++) {
        fb_char(s, cx, y, *p, color);
        cx += 8 * s->scale;
        if (cx >= s->w) return;
    }
}

static int fb_u2s(char *out, i64 v) {
    int n = 0;
    char t[20];
    if (v == 0) t[n++] = '0';
    while (v > 0) { t[n++] = (char)('0' + (v % 10)); v /= 10; }
    for (int i = 0; i < n; i++) out[i] = t[n - 1 - i];
    out[n] = 0;
    return n;
}

static void fb_dump_ppm(const struct fb_screen *s, const char *path) {
    int fd = open_wr(path);
    if (fd < 0) return;
    int step = 2;
    i64 ow = s->w / step, oh = s->h / step;
    char hdr[64]; int hi = 0;
    const char *pfx = "P6\n";
    while (*pfx) hdr[hi++] = *pfx++;
    char num[24]; int ni = fb_u2s(num, ow);
    for (int i = 0; i < ni; i++) hdr[hi++] = num[i];
    hdr[hi++] = ' ';
    ni = fb_u2s(num, oh);
    for (int i = 0; i < ni; i++) hdr[hi++] = num[i];
    hdr[hi++] = '\n'; hdr[hi++] = '2'; hdr[hi++] = '5'; hdr[hi++] = '5'; hdr[hi++] = '\n';
    sys3(SYS_write, fd, (i64)hdr, hi);
    char line[4096];
    for (i64 y = 0; y < oh; y++) {
        int li = 0;
        char *row = s->mem + (y * step) * s->stride;
        for (i64 x = 0; x < ow; x++) {
            i64 off = (x * step) * 4;
            unsigned char bb = (unsigned char)row[off];
            unsigned char gg = (unsigned char)row[off + 1];
            unsigned char rr = (unsigned char)row[off + 2];
            line[li++] = (char)rr; line[li++] = (char)gg; line[li++] = (char)bb;
            if (li > 4000) { sys3(SYS_write, fd, (i64)line, li); li = 0; }
        }
        if (li) sys3(SYS_write, fd, (i64)line, li);
    }
    sys1(SYS_close, fd);
}

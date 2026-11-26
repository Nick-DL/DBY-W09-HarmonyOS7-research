/*
 * fb_screen.h - live boot-log renderer for DBY recovery.
 *
 * The DBY recovery kernel leaves the panel in Qualcomm "continuous splash"
 * (command mode) state: the legacy fb0 device is only a 640 KB dummy buffer
 * and never reaches the panel.  Stock Huawei recovery draws its UI through
 * DRM/KMS, so this file implements a minimal DRM legacy setup:
 *
 *   /dev/dri/card0 -> GETRESOURCES -> GETCONNECTOR/GETENCODER
 *   -> CREATE_DUMB x2 -> MAP_DUMB -> ADDFB -> SETCRTC
 *   -> draw into the back buffer -> PAGE_FLIP (ping-pong, forces a new frame)
 *
 * On success the current boot log is rendered on the real panel.  If DRM
 * setup fails we fall back to the (dummy) fb0 path so the snapshot logic still
 * runs.  PPM snapshots are saved for off-device verification.
 */
#include "font8x16.h"

#ifndef SEEK_SET
#define SEEK_SET 0
#endif
#ifndef SEEK_END
#define SEEK_END 2
#endif

#define FBIOGET_VSCREENINFO 0x4600
#define FBIOGET_FSCREENINFO 0x4602
#define FBIOPUT_VSCREENINFO 0x4601
#define FBIOBLANK 0x4611
#define FB_PROT_RW 3
#define FB_MAP_SHARED 1

static const char *fb_kmsg_path = "/mnt/cache/h7-bringup/h7-kmsg-ds.txt";
static const char *fb_snap_path = "/mnt/cache/h7-bringup/fb-snap.ppm";
static const char *fb_bl_path = "/sys/class/backlight/panel0-backlight/brightness";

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

#define FB_MAXLINES 60
#define FB_LINECHARS 118
static char g_lines[FB_MAXLINES][FB_LINECHARS + 1];
static int g_nlines = 0;

static int fb_is_spam(const char *s) {
    const char *exc[20] = {"kworker/", "FG_", "power_vote", "PMIC", "fg_", "batt",
                           "charger", "usb_", "WB:", "ALG:", "cap_learning", "SMB",
                           "cpufreq", "msm_thermal", "cpuidle", "devfreq", "cur_now",
                           "fg_delta", "FG_DELTA", "hwlog"};
    for (int k = 0; k < 20; k++) {
        const char *kw = exc[k];
        for (const char *q = s; *q; q++) {
            const char *a = q; const char *b = kw;
            while (*a && *b && *a == *b) { a++; b++; }
            if (!*b) return 1;
        }
    }
    return 0;
}
static int fb_kw(const char *s) {
    const char *inc[14] = {"[pid=", "Init]", "ERROR", "[H7MLOG]", "H7DS", "kickdog",
                           "bootfail", "Service", "service", "wait for file",
                           "Exec cmd", "SELINUX", "sub init", "Access file"};
    if (fb_is_spam(s)) return 0;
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
            if ((!filter && !fb_is_spam(l)) || fb_kw(l)) {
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

/* ---- G4 self-drawn H7 first frame (fallback; no GPU / no H7 libs) ---- */
#include "splash_section.h"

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

/* legacy DRM uapi structs used by fb_drm_init2 */
#define DRM_IOCTL_BASE 'd'
#define DRM_IO(nr) ((unsigned long)((DRM_IOCTL_BASE << 8) | (nr)))
#define DRM_IOWR(nr, type) ((unsigned long)((3U << 30) | ((sizeof(type) & 0x3FFF) << 16) | \
                                            ((unsigned int)DRM_IOCTL_BASE << 8) | (nr)))

struct drm_mode_card_res {
    unsigned long long fb_id_ptr;
    unsigned long long crtc_id_ptr;
    unsigned long long connector_id_ptr;
    unsigned long long encoder_id_ptr;
    unsigned int count_fbs;
    unsigned int count_crtcs;
    unsigned int count_connectors;
    unsigned int count_encoders;
    unsigned int min_width, max_width, min_height, max_height;
};
struct drm_mode_modeinfo {
    unsigned int clock;
    unsigned short hdisplay, hsync_start, hsync_end, htotal, hskew;
    unsigned short vdisplay, vsync_start, vsync_end, vtotal, vscan;
    unsigned int vrefresh;
    unsigned int flags;
    unsigned int type;
    char name[32];
};
struct drm_mode_get_connector {
    unsigned long long encoders_ptr;
    unsigned long long modes_ptr;
    unsigned long long props_ptr;
    unsigned long long prop_values_ptr;
    unsigned int count_modes;
    unsigned int count_props;
    unsigned int count_encoders;
    unsigned int encoder_id;
    unsigned int connector_id;
    unsigned int connector_type;
    unsigned int connector_type_id;
    unsigned int connection;
    unsigned int mm_width;
    unsigned int mm_height;
    unsigned int subpixel;
    unsigned int pad;
};
struct drm_mode_get_encoder {
    unsigned int encoder_id;
    unsigned int encoder_type;
    unsigned int crtc_id;
    unsigned int possible_crtcs;
    unsigned int possible_clones;
};
struct drm_mode_create_dumb {
    unsigned int height;
    unsigned int width;
    unsigned int bpp;
    unsigned int flags;
    unsigned int handle;
    unsigned int pitch;
    unsigned long long size;
};
struct drm_mode_map_dumb {
    unsigned int handle;
    unsigned int pad;
    unsigned long long offset;
};
struct drm_mode_fb_cmd {
    unsigned int fb_id;
    unsigned int width;
    unsigned int height;
    unsigned int pitch;
    unsigned int bpp;
    unsigned int depth;
    unsigned int handle;
};

#define DRM_IOW(nr, type) ((unsigned long)((1U << 30) | ((sizeof(type) & 0x3FFF) << 16) | \
                                          ((unsigned int)DRM_IOCTL_BASE << 8) | (nr)))
struct drm_set_client_cap {
    unsigned long long capability;
    unsigned long long value;
};
#define DRM_IOCTL_SET_CLIENT_CAP DRM_IOW(0x0d, struct drm_set_client_cap)
#define DRM_CLIENT_CAP_UNIVERSAL_PLANES 2
#define DRM_CLIENT_CAP_ATOMIC 3

#define DRM_IOCTL_SET_MASTER DRM_IO(0x1e)
#define DRM_IOCTL_DROP_MASTER DRM_IO(0x1f)
#define DRM_IOCTL_MODE_GETRESOURCES DRM_IOWR(0xA0, struct drm_mode_card_res)
#define DRM_IOCTL_MODE_GETCONNECTOR DRM_IOWR(0xA7, struct drm_mode_get_connector)
#define DRM_IOCTL_MODE_GETENCODER DRM_IOWR(0xA6, struct drm_mode_get_encoder)
#define DRM_IOCTL_MODE_CREATE_DUMB DRM_IOWR(0xB2, struct drm_mode_create_dumb)
#define DRM_IOCTL_MODE_MAP_DUMB DRM_IOWR(0xB3, struct drm_mode_map_dumb)
#define DRM_IOCTL_MODE_ADDFB DRM_IOWR(0xAE, struct drm_mode_fb_cmd)

#define DRM_MODE_CONNECTED 1
#define DRM_MODE_CONNECTOR_DSI 16

static int drm2_streq(const char *a, const char *b) {
    while (*a && *b && *a == *b) { a++; b++; }
    return (*a == *b) ? 0 : 1;
}
#define str_cmp drm2_streq

/*
 * drm2_section.h - replacement DRM section for fb_screen.h implementing the
 * Android-style two-plane layout (left/right 800px halves of one 1600x2560
 * framebuffer, one plane per DSI mixer) through atomic commits.
 */
#define DRM_IOCTL_MODE_GETPROPERTY ((unsigned long)((3U << 30) | ((sizeof(struct drm_mode_get_property) & 0x3FFF) << 16) | (('d') << 8) | 0xAA))
#define DRM_IOCTL_MODE_GETPLANERESOURCES ((unsigned long)((3U << 30) | ((sizeof(struct drm_mode_get_plane_res) & 0x3FFF) << 16) | (('d') << 8) | 0xB5))
#define DRM_IOCTL_MODE_GETPLANE ((unsigned long)((3U << 30) | ((sizeof(struct drm_mode_get_plane) & 0x3FFF) << 16) | (('d') << 8) | 0xB6))
#define DRM_IOCTL_MODE_OBJ_GETPROPERTIES ((unsigned long)((3U << 30) | ((sizeof(struct drm_mode_obj_get_properties) & 0x3FFF) << 16) | (('d') << 8) | 0xB9))
#define DRM_IOCTL_MODE_ATOMIC ((unsigned long)((3U << 30) | ((sizeof(struct drm_mode_atomic) & 0x3FFF) << 16) | (('d') << 8) | 0xBC))
#define DRM_IOCTL_MODE_CREATEPROPBLOB ((unsigned long)((3U << 30) | ((sizeof(struct drm_mode_create_blob) & 0x3FFF) << 16) | (('d') << 8) | 0xBD))

#define DRM_MODE_OBJECT_CRTC 0xcccccccc
#define DRM_MODE_OBJECT_CONNECTOR 0xc0c0c0c0
#define DRM_MODE_OBJECT_PLANE 0xeeeeeeee

#define DRM_PLANE_TYPE_PRIMARY 1
#define DRM_PLANE_TYPE_OVERLAY 0

#define DRM_MODE_ATOMIC_ALLOW_MODESET 0x1

struct drm_mode_get_property {
    unsigned long long values_ptr;
    unsigned long long enum_blob_ptr;
    unsigned int prop_id;
    unsigned int flags;
    char name[32];
    unsigned int count_values;
    unsigned int count_enum_blobs;
};
struct drm_mode_get_plane_res {
    unsigned long long plane_id_ptr;
    unsigned int count_planes;
    unsigned int pad;
};
struct drm_mode_get_plane {
    unsigned int plane_id;
    unsigned int crtc_id;
    unsigned int fb_id;
    unsigned int possible_crtcs;
    unsigned int gamma_size;
    unsigned int count_format_types;
    unsigned long long format_type_ptr;
};
struct drm_mode_obj_get_properties {
    unsigned long long props_ptr;
    unsigned long long prop_values_ptr;
    unsigned int count_props;
    unsigned int obj_id;
    unsigned int obj_type;
    unsigned int pad;
};
struct drm_mode_create_blob {
    unsigned long long data;
    unsigned int length;
    unsigned int blob_id;
};
struct drm_mode_atomic {
    unsigned int flags;
    unsigned int count_objs;
    unsigned long long objs_ptr;
    unsigned long long count_props_ptr;
    unsigned long long props_ptr;
    unsigned long long prop_values_ptr;
    unsigned long long reserved;
    unsigned long long user_data;
};

#define DRM_ATOMIC_MAX_PROPS 40
struct drm_atomic_req {
    unsigned int objs[8];
    unsigned int nobjs;
    unsigned int props[DRM_ATOMIC_MAX_PROPS];
    unsigned long long vals[DRM_ATOMIC_MAX_PROPS];
    unsigned int count_props[8];
    unsigned int nprops;
};

struct drm_plane_info {
    unsigned int id;
    unsigned int type;
    unsigned int zpos_id;
    unsigned int fb_id_id;
    unsigned int crtc_id_id;
    unsigned int src_x_id, src_y_id, src_w_id, src_h_id;
    unsigned int crtc_x_id, crtc_y_id, crtc_w_id, crtc_h_id;
    int valid;
};

struct fb_drm_state2 {
    int fd;
    unsigned int crtc_id;
    unsigned int conn_id;
    struct drm_mode_modeinfo mode;
    unsigned int blob_id;
    unsigned int crtc_prop_active, crtc_prop_mode;
    unsigned int conn_prop_crtc;
    struct drm_plane_info planes[8];
    int nplanes;
    int plane_a, plane_b;      /* indexes into planes[] */
    unsigned int fb_id[2];
    unsigned int handle[2];
    char *mem[2];
    i64 size[2];
    int cur;
    int next;
    int legacy;
    int planes_ok;
};

static i64 drm2_ioctl(int fd, unsigned long req, void *arg) {
    return sys4(SYS_ioctl, fd, (i64)req, (i64)arg, 0);
}

static int drm2_logged_target = 0;
static unsigned long long drm2_get_prop_value(int fd, unsigned int obj_id,
                                              unsigned int obj_type,
                                              const char *name, unsigned int *prop_id_out) {
    if (!drm2_logged_target) {
        drm2_logged_target = 1;
        mlog("drm2 t0", (i64)(unsigned char)name[0]);
        mlog("drm2 t1", (i64)(unsigned char)name[1]);
        mlog("drm2 t2", (i64)(unsigned char)name[2]);
        mlog("drm2 t3", (i64)(unsigned char)name[3]);
        mlog("drm2 t4", (i64)(unsigned char)name[4]);
        mlog("drm2 t5", (i64)(unsigned char)name[5]);
    }
    unsigned int props[80];
    unsigned long long vals[80];
    struct drm_mode_obj_get_properties gp;
    for (i64 i = 0; i < (i64)sizeof(gp); i++) ((char *)&gp)[i] = 0;
    gp.props_ptr = (unsigned long long)(i64)props;
    gp.prop_values_ptr = (unsigned long long)(i64)vals;
    gp.count_props = 80;
    gp.obj_id = obj_id;
    gp.obj_type = obj_type;
    {
        i64 rr = drm2_ioctl(fd, DRM_IOCTL_MODE_OBJ_GETPROPERTIES, &gp);
        mlog("drm2 objprops ret", rr);
        mlog("drm2 objprops cnt", (i64)gp.count_props);
        mlog("drm2 objprops type", (i64)obj_type);
        if (rr != 0) return (unsigned long long)-1;
    }
    int n = (int)gp.count_props;
    if (n > 80) n = 80;
    for (int i = 0; i < n; i++) {
        struct drm_mode_get_property pr;
        for (i64 k = 0; k < (i64)sizeof(pr); k++) ((char *)&pr)[k] = 0;
        pr.prop_id = props[i];
        i64 rp = drm2_ioctl(fd, DRM_IOCTL_MODE_GETPROPERTY, &pr);
        if (i < 46) {
            mlog("drm2 getprop ret", rp);
            mlog("drm2 getprop pid", (i64)pr.prop_id);
            for (int z = 0; z < 12; z++) mlog("drm2 nz", (i64)(unsigned char)pr.name[z]);
            mlog("drm2 nend", 1);
        }
        if (rp != 0) continue;
        if (str_cmp(pr.name, name) == 0) {
            if (prop_id_out) *prop_id_out = pr.prop_id;
            return vals[i];
        }
    }
    return (unsigned long long)-1;
}

static unsigned int drm2_find_prop(int fd, unsigned int obj_id, unsigned int obj_type, const char *name) {
    unsigned int pid = 0;
    unsigned long long v = drm2_get_prop_value(fd, obj_id, obj_type, name, &pid);
    if (v == (unsigned long long)-1) return 0;
    return pid;
}

static void drm2_req_init(struct drm_atomic_req *r) {
    for (i64 i = 0; i < (i64)sizeof(*r); i++) ((char *)r)[i] = 0;
}
static void drm2_req_obj(struct drm_atomic_req *r, unsigned int obj) {
    r->objs[r->nobjs] = obj;
    r->count_props[r->nobjs] = 0;
    r->nobjs++;
}
static void drm2_req_prop(struct drm_atomic_req *r, unsigned int prop, unsigned long long val) {
    r->props[r->nprops] = prop;
    r->vals[r->nprops] = val;
    r->nprops++;
    r->count_props[r->nobjs - 1]++;
}

static int drm2_commit(int fd, struct drm_atomic_req *r, unsigned int flags) {
    struct drm_mode_atomic a;
    for (i64 i = 0; i < (i64)sizeof(a); i++) ((char *)&a)[i] = 0;
    a.flags = flags;
    a.count_objs = r->nobjs;
    a.objs_ptr = (unsigned long long)(i64)r->objs;
    a.count_props_ptr = (unsigned long long)(i64)r->count_props;
    a.props_ptr = (unsigned long long)(i64)r->props;
    a.prop_values_ptr = (unsigned long long)(i64)r->vals;
    return (int)drm2_ioctl(fd, DRM_IOCTL_MODE_ATOMIC, &a);
}

/* enumerate candidate planes for our crtc */
static int drm2_enum_planes(struct fb_drm_state2 *st, int ncrtc, unsigned int *crtcs, int crtc_idx) {
    unsigned int ids[64];
    struct drm_mode_get_plane_res pr;
    for (i64 i = 0; i < (i64)sizeof(pr); i++) ((char *)&pr)[i] = 0;
    pr.plane_id_ptr = (unsigned long long)(i64)ids;
    pr.count_planes = 64;
    { i64 rpr = drm2_ioctl(st->fd, DRM_IOCTL_MODE_GETPLANERESOURCES, &pr); mlog("drm2 planeres ret", rpr); mlog("drm2 planeres cnt", (i64)pr.count_planes); if (rpr != 0) return -1; }
    int total = (int)pr.count_planes;
    if (total > 64) total = 64;
    st->nplanes = 0;
    for (int i = 0; i < total; i++) {
        struct drm_mode_get_plane g;
        for (i64 k = 0; k < (i64)sizeof(g); k++) ((char *)&g)[k] = 0;
        g.plane_id = ids[i];
        if (drm2_ioctl(st->fd, DRM_IOCTL_MODE_GETPLANE, &g) != 0) continue;
        if (!(g.possible_crtcs & (1u << crtc_idx))) continue;
        unsigned int typ = 0;
        unsigned int pid_type = 0;
        unsigned long long tv = drm2_get_prop_value(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "type", &pid_type);
        typ = (unsigned int)tv;
        if (tv == (unsigned long long)-1) continue;
        if (typ == 2) continue; /* cursor */
        if (st->nplanes >= 8) break;
        struct drm_plane_info *pi = &st->planes[st->nplanes];
        for (i64 k = 0; k < (i64)sizeof(*pi); k++) ((char *)pi)[k] = 0;
        pi->id = ids[i];
        pi->type = typ;
        pi->zpos_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "zpos");
        pi->fb_id_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "FB_ID");
        pi->crtc_id_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "CRTC_ID");
        pi->src_x_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "SRC_X");
        pi->src_y_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "SRC_Y");
        pi->src_w_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "SRC_W");
        pi->src_h_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "SRC_H");
        pi->crtc_x_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "CRTC_X");
        pi->crtc_y_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "CRTC_Y");
        pi->crtc_w_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "CRTC_W");
        pi->crtc_h_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "CRTC_H");
        if (!pi->fb_id_id || !pi->crtc_id_id || !pi->src_x_id || !pi->src_w_id ||
            !pi->crtc_x_id || !pi->crtc_w_id) {
            continue;
        }
        pi->valid = 1;
        st->nplanes++;
    }
    mlog("drm2 nplanes", st->nplanes);
    for (int i = 0; i < st->nplanes; i++) mlog("drm2 plane id", (i64)st->planes[i].id);
    (void)ncrtc; (void)crtcs;
    return st->nplanes > 0 ? 0 : -1;
}

static int drm2_plane_config(struct fb_drm_state2 *st, struct drm_atomic_req *r,
                             int pidx, unsigned int fb, int half, int allow_modeset) {
    struct drm_plane_info *pi = &st->planes[pidx];
    drm2_req_obj(r, pi->id);
    drm2_req_prop(r, pi->fb_id_id, (unsigned long long)fb);
    drm2_req_prop(r, pi->crtc_id_id, (unsigned long long)st->crtc_id);
    drm2_req_prop(r, pi->src_x_id, (unsigned long long)(half ? (800ULL << 16) : 0ULL));
    if (pi->src_y_id) drm2_req_prop(r, pi->src_y_id, 0);
    drm2_req_prop(r, pi->src_w_id, (unsigned long long)(800ULL << 16));
    if (pi->src_h_id) drm2_req_prop(r, pi->src_h_id, (unsigned long long)(2560ULL << 16));
    drm2_req_prop(r, pi->crtc_x_id, (unsigned long long)(half ? 800 : 0));
    if (pi->crtc_y_id) drm2_req_prop(r, pi->crtc_y_id, 0);
    drm2_req_prop(r, pi->crtc_w_id, 800);
    if (pi->crtc_h_id) drm2_req_prop(r, pi->crtc_h_id, 2560);
    if (pi->zpos_id) drm2_req_prop(r, pi->zpos_id, (unsigned long long)(half ? 1 : 0));
    (void)allow_modeset;
    return 0;
}

/* try all plane pairs until an atomic commit succeeds */
static int drm2_try_pairs(struct fb_drm_state2 *st, unsigned int fb) {
    for (int a = 0; a < st->nplanes; a++) {
        for (int b = 0; b < st->nplanes; b++) {
            if (a == b) continue;
            struct drm_atomic_req r;
            drm2_req_init(&r);
            drm2_req_obj(&r, st->crtc_id);
            if (st->crtc_prop_active) drm2_req_prop(&r, st->crtc_prop_active, 1);
            if (st->crtc_prop_mode) drm2_req_prop(&r, st->crtc_prop_mode, (unsigned long long)st->blob_id);
            drm2_req_obj(&r, st->conn_id);
            if (st->conn_prop_crtc) drm2_req_prop(&r, st->conn_prop_crtc, (unsigned long long)st->crtc_id);
            drm2_plane_config(st, &r, a, fb, 0, 1);
            drm2_plane_config(st, &r, b, fb, 1, 1);
            int ret = drm2_commit(st->fd, &r, DRM_MODE_ATOMIC_ALLOW_MODESET);
            mlog("drm2 pair try", (i64)a * 100 + b);
            mlog("drm2 pair ret", ret);
            if (ret == 0) {
                st->plane_a = a;
                st->plane_b = b;
                mlog("drm2 plane_a", (i64)st->planes[a].id);
                mlog("drm2 plane_b", (i64)st->planes[b].id);
                return 0;
            }
        }
    }
    return -1;
}

/*
 * legacy plane path: SETCRTC (works, no properties needed) + SETPLANE for the
 * two 800px halves, exactly like Android's composer layout.
 */
struct drm_mode_crtc {
    unsigned long long set_connectors_ptr;
    unsigned int count_connectors;
    unsigned int crtc_id;
    unsigned int fb_id;
    unsigned int x, y;
    unsigned int gamma_size;
    unsigned int mode_valid;
    struct drm_mode_modeinfo mode;
};
struct drm_mode_set_plane {
    unsigned int plane_id;
    unsigned int crtc_id;
    unsigned int fb_id;
    unsigned int flags;
    int crtc_x, crtc_y;
    unsigned int crtc_w, crtc_h;
    unsigned int src_x, src_y;
    unsigned int src_h, src_w;
};
#define DRM_IOCTL_MODE_SETCRTC ((unsigned long)((3U << 30) | ((sizeof(struct drm_mode_crtc) & 0x3FFF) << 16) | (('d') << 8) | 0xA2))
#define DRM_IOCTL_MODE_SETPLANE ((unsigned long)((3U << 30) | ((sizeof(struct drm_mode_set_plane) & 0x3FFF) << 16) | (('d') << 8) | 0xB7))

static int fb_drm_legacy_setcrtc(struct fb_drm_state2 *st, struct drm_mode_modeinfo *mode, unsigned int fb) {
    struct drm_mode_crtc c;
    for (i64 i = 0; i < (i64)sizeof(c); i++) ((char *)&c)[i] = 0;
    c.crtc_id = st->crtc_id;
    c.fb_id = fb;
    c.set_connectors_ptr = (unsigned long long)(i64)&st->conn_id;
    c.count_connectors = 1;
    c.mode_valid = 1;
    {
        char *dst = (char *)&c.mode;
        char *srcm = (char *)mode;
        for (i64 k = 0; k < (i64)sizeof(c.mode); k++) dst[k] = srcm[k];
    }
    i64 r = drm2_ioctl(st->fd, DRM_IOCTL_MODE_SETCRTC, &c);
    mlog("drm2 legacy setcrtc", r);
    return r == 0 ? 0 : -1;
}

static int fb_drm_legacy_setplane(struct fb_drm_state2 *st, unsigned int plane,
                                  unsigned int fb, int half) {
    struct drm_mode_set_plane p;
    for (i64 i = 0; i < (i64)sizeof(p); i++) ((char *)&p)[i] = 0;
    p.plane_id = plane;
    p.crtc_id = st->crtc_id;
    p.fb_id = fb;
    p.crtc_x = half ? 800 : 0;
    p.crtc_y = 0;
    p.crtc_w = 800;
    p.crtc_h = 2560;
    p.src_x = (half ? 800 : 0) << 16;
    p.src_y = 0;
    p.src_w = 800 << 16;
    p.src_h = 2560 << 16;
    return (int)drm2_ioctl(st->fd, DRM_IOCTL_MODE_SETPLANE, &p);
}

static int fb_drm_legacy_setup(struct fb_drm_state2 *st, unsigned int fb) {
    if (fb_drm_legacy_setcrtc(st, &st->mode, fb) != 0) return -1;
    /* enumerate overlay/primary candidates (GETPLANE works without properties) */
    unsigned int ids[64];
    struct drm_mode_get_plane_res pr;
    for (i64 i = 0; i < (i64)sizeof(pr); i++) ((char *)&pr)[i] = 0;
    pr.plane_id_ptr = (unsigned long long)(i64)ids;
    pr.count_planes = 64;
    if (drm2_ioctl(st->fd, DRM_IOCTL_MODE_GETPLANERESOURCES, &pr) != 0) return -1;
    int total = (int)pr.count_planes;
    if (total > 64) total = 64;
    unsigned int cand[16];
    int ncand = 0;
    for (int i = 0; i < total && ncand < 16; i++) {
        struct drm_mode_get_plane g;
        for (i64 k = 0; k < (i64)sizeof(g); k++) ((char *)&g)[k] = 0;
        g.plane_id = ids[i];
        if (drm2_ioctl(st->fd, DRM_IOCTL_MODE_GETPLANE, &g) != 0) continue;
        /* possible_crtcs bitmask refers to the crtc list order; accept if any bit set */
        if (!g.possible_crtcs) continue;
        cand[ncand++] = ids[i];
    }
    mlog("drm2 legacy cand", ncand);
    for (int a = 0; a < ncand; a++) {
        int ra = fb_drm_legacy_setplane(st, cand[a], fb, 0);
        mlog("drm2 lp a ret", ra);
        if (ra != 0) continue;
        for (int b = 0; b < ncand; b++) {
            if (b == a) continue;
            int rb = fb_drm_legacy_setplane(st, cand[b], fb, 1);
            mlog("drm2 lp b ret", rb);
            if (rb == 0) {
                st->plane_a = cand[a];
                st->plane_b = cand[b];
                mlog("drm2 legacy plane_a", (i64)cand[a]);
                mlog("drm2 legacy plane_b", (i64)cand[b]);
                return 0;
            }
        }
    }
    mlog("drm2 legacy no pair", 0);
    return -1;
}

/* try plane pairs with NO crtc mode/active changes (crtc already active) */
static int drm2_try_pairs_nomode(struct fb_drm_state2 *st, unsigned int fb) {
    for (int a = 0; a < st->nplanes; a++) {
        for (int b = 0; b < st->nplanes; b++) {
            if (a == b) continue;
            struct drm_atomic_req r;
            drm2_req_init(&r);
            drm2_plane_config(st, &r, a, fb, 0, 1);
            drm2_plane_config(st, &r, b, fb, 1, 1);
            int ret = drm2_commit(st->fd, &r, 0);
            if (ret == 0) {
                st->plane_a = a;
                st->plane_b = b;
                mlog("nomode pair ok", (i64)st->planes[a].id * 1000 + st->planes[b].id);
                return 0;
            }
            mlog("nomode pair ret", ret);
        }
    }
    return -1;
}

static int fb_drm_init2(struct fb_drm_state2 *st, struct fb_screen *s) {
    static unsigned int crtcs[8], conns[8], encs[8];
    static struct drm_mode_modeinfo modes[32];
    static unsigned int enc_ids[8];
    static unsigned int conn_encs[8];
    for (i64 i = 0; i < (i64)sizeof(*st); i++) ((char *)st)[i] = 0;
    st->fd = -1;
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev/dri", 0755);
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/dri/card0", S_IFCHR | 0666, makedev(226, 0));
    int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/dri/card0", 2, 0, 0, 0);
    if (fd < 0) { mlog("drm2 open fail", fd); return -1; }
    st->fd = fd;
    { i64 mret = drm2_ioctl(fd, DRM_IOCTL_SET_MASTER, 0); mlog("drm2 master ret", mret); }
    {
        struct drm_set_client_cap cap;
        cap.capability = DRM_CLIENT_CAP_UNIVERSAL_PLANES; cap.value = 1;
        i64 c1 = drm2_ioctl(fd, DRM_IOCTL_SET_CLIENT_CAP, &cap);
        cap.capability = DRM_CLIENT_CAP_ATOMIC; cap.value = 1;
        i64 c2 = drm2_ioctl(fd, DRM_IOCTL_SET_CLIENT_CAP, &cap);
        mlog("drm2 cap planes", c1);
        mlog("drm2 cap atomic", c2);
    }

    struct drm_mode_card_res res;
    for (i64 i = 0; i < (i64)sizeof(res); i++) ((char *)&res)[i] = 0;
    res.crtc_id_ptr = (unsigned long long)(i64)crtcs;
    res.connector_id_ptr = (unsigned long long)(i64)conns;
    res.encoder_id_ptr = (unsigned long long)(i64)encs;
    res.count_crtcs = 8; res.count_connectors = 8; res.count_encoders = 8;
    if (drm2_ioctl(fd, DRM_IOCTL_MODE_GETRESOURCES, &res) != 0) { sys1(SYS_close, fd); return -1; }
    int ncrtc = (int)res.count_crtcs; if (ncrtc > 8) ncrtc = 8;
    int nconn = (int)res.count_connectors; if (nconn > 8) nconn = 8;

    int found = 0;
    int crtc_idx = -1;
    for (int pass = 0; pass < 2 && !found; pass++) {
        for (int i = 0; i < nconn && !found; i++) {
            struct drm_mode_get_connector c;
            for (i64 k = 0; k < (i64)sizeof(c); k++) ((char *)&c)[k] = 0;
            c.connector_id = conns[i];
            c.modes_ptr = (unsigned long long)(i64)modes;
            c.count_modes = 32;
            c.encoders_ptr = (unsigned long long)(i64)conn_encs;
            c.count_encoders = 8;
            if (drm2_ioctl(fd, DRM_IOCTL_MODE_GETCONNECTOR, &c) != 0) continue;
            if (c.connection != DRM_MODE_CONNECTED || c.count_modes == 0) continue;
            if (pass == 0 && c.connector_type != DRM_MODE_CONNECTOR_DSI) continue;
            unsigned int enc_id = c.encoder_id;
            if (!enc_id && c.count_encoders > 0) enc_id = conn_encs[0];
            unsigned int crtc_sel = 0;
            unsigned int possible = 0;
            if (enc_id) {
                struct drm_mode_get_encoder e;
                for (i64 k = 0; k < (i64)sizeof(e); k++) ((char *)&e)[k] = 0;
                e.encoder_id = enc_id;
                if (drm2_ioctl(fd, DRM_IOCTL_MODE_GETENCODER, &e) != 0) continue;
                possible = e.possible_crtcs;
                crtc_sel = e.crtc_id;
            }
            if (!crtc_sel) {
                for (int idx = 0; idx < ncrtc; idx++) {
                    if (possible & (1u << idx)) { crtc_sel = crtcs[idx]; crtc_idx = idx; break; }
                }
            } else {
                for (int idx = 0; idx < ncrtc; idx++) if (crtcs[idx] == crtc_sel) crtc_idx = idx;
            }
            if (!crtc_sel) continue;
            st->crtc_id = crtc_sel;
            st->conn_id = c.connector_id;
            {
                char *dst = (char *)&st->mode;
                char *srcm = (char *)&modes[0];
                for (i64 k = 0; k < (i64)sizeof(st->mode); k++) dst[k] = srcm[k];
            }
            found = 1;
        }
    }
    if (!found || crtc_idx < 0) { mlog("drm2 no crtc", 0); sys1(SYS_close, fd); return -1; }
    mlog("drm2 crtc", (i64)st->crtc_id);
    mlog("drm2 conn", (i64)st->conn_id);
    mlog("drm2 mode w", (i64)st->mode.hdisplay);
    mlog("drm2 mode h", (i64)st->mode.vdisplay);

    /* mode blob */
    {
        struct drm_mode_create_blob cb;
        for (i64 i = 0; i < (i64)sizeof(cb); i++) ((char *)&cb)[i] = 0;
        cb.data = (unsigned long long)(i64)&st->mode;
        cb.length = (unsigned int)sizeof(st->mode);
        int rb = (int)drm2_ioctl(fd, DRM_IOCTL_MODE_CREATEPROPBLOB, &cb);
        mlog("drm2 blob ret", rb);
        if (rb != 0) { sys1(SYS_close, fd); return -1; }
        st->blob_id = cb.blob_id;
    }
    st->crtc_prop_active = drm2_find_prop(fd, st->crtc_id, DRM_MODE_OBJECT_CRTC, "ACTIVE");
    st->crtc_prop_mode = drm2_find_prop(fd, st->crtc_id, DRM_MODE_OBJECT_CRTC, "MODE_ID");
    st->conn_prop_crtc = drm2_find_prop(fd, st->conn_id, DRM_MODE_OBJECT_CONNECTOR, "CRTC_ID");
    mlog("drm2 prop crtc_active", (i64)st->crtc_prop_active);
    mlog("drm2 prop crtc_mode", (i64)st->crtc_prop_mode);
    mlog("drm2 prop conn_crtc", (i64)st->conn_prop_crtc);
    if (!st->crtc_prop_active || !st->crtc_prop_mode || !st->conn_prop_crtc) {
        mlog("drm2 props missing -> legacy", 1);
        st->legacy = 1;
    }

    if (!st->legacy) {
        if (drm2_enum_planes(st, ncrtc, crtcs, crtc_idx) != 0) { sys1(SYS_close, fd); return -1; }
    }

    i64 w = st->mode.hdisplay, h = st->mode.vdisplay;
    for (int b = 0; b < 2; b++) {
        struct drm_mode_create_dumb cd;
        for (i64 k = 0; k < (i64)sizeof(cd); k++) ((char *)&cd)[k] = 0;
        cd.width = (unsigned int)w; cd.height = (unsigned int)h; cd.bpp = 32;
        if (drm2_ioctl(fd, DRM_IOCTL_MODE_CREATE_DUMB, &cd) != 0) { mlog("drm2 dumb fail", b); sys1(SYS_close, fd); return -1; }
        st->handle[b] = cd.handle;
        st->size[b] = (i64)cd.pitch * h;
        struct drm_mode_map_dumb md;
        for (i64 k = 0; k < (i64)sizeof(md); k++) ((char *)&md)[k] = 0;
        md.handle = cd.handle;
        if (drm2_ioctl(fd, DRM_IOCTL_MODE_MAP_DUMB, &md) != 0) { mlog("drm2 mapdumb fail", b); sys1(SYS_close, fd); return -1; }
        char *m = (char *)sys6(SYS_mmap, 0, st->size[b], FB_PROT_RW, FB_MAP_SHARED, fd, (i64)md.offset);
        if (!m || (i64)m == -1) { mlog("drm2 mmap fail", b); sys1(SYS_close, fd); return -1; }
        st->mem[b] = m;
        struct drm_mode_fb_cmd fc;
        for (i64 k = 0; k < (i64)sizeof(fc); k++) ((char *)&fc)[k] = 0;
        fc.width = (unsigned int)w; fc.height = (unsigned int)h;
        fc.pitch = cd.pitch; fc.bpp = 32; fc.depth = 24; fc.handle = cd.handle;
        if (drm2_ioctl(fd, DRM_IOCTL_MODE_ADDFB, &fc) != 0) { mlog("drm2 addfb fail", b); sys1(SYS_close, fd); return -1; }
        st->fb_id[b] = fc.fb_id;
    }
    mlog("drm2 fb0", (i64)st->fb_id[0]);
    mlog("drm2 fb1", (i64)st->fb_id[1]);

    /* 1) known-good legacy modeset on fb0 */
    if (fb_drm_legacy_setcrtc(st, &st->mode, st->fb_id[0]) != 0) {
        mlog("drm2 legacy setcrtc fail", 0);
        sys1(SYS_close, fd);
        return -1;
    }
    mlog("drm2 legacy setcrtc ok", 1);
    st->planes_ok = 0;
    /* 2) switch to Android-style two-plane layout via atomic commit
     *    (crtc is already active, so only plane changes are submitted) */
    if (!st->legacy && drm2_enum_planes(st, ncrtc, crtcs, crtc_idx) == 0) {
        if (drm2_try_pairs_nomode(st, st->fb_id[0]) == 0) {
            st->planes_ok = 1;
            mlog("drm2 atomic planes ok", 1);
        } else {
            mlog("drm2 atomic planes fail", 1);
        }
    }
    if (!st->planes_ok) {
        st->legacy = 1;
        mlog("drm2 fallback legacy one plane", 1);
    }
    /* paint buffer 0 with the caller-provided draw later; flip starts at buffer 1 */
    st->cur = 0;
    st->next = 1;
    s->mem = st->mem[0];
    s->w = w; s->h = h;
    s->stride = st->size[0] / (h > 0 ? h : 1);
    s->bpp = 32;
    s->scale = w >= 1200 ? 2 : 1;
    fb_sysfs_write(fb_bl_path, "3000");
    return 0;
}

static void fb_drm_commit2(struct fb_drm_state2 *st) {
    if (st->legacy) {
        int r1 = fb_drm_legacy_setplane(st, st->plane_a, st->fb_id[st->next], 0);
        int r2 = fb_drm_legacy_setplane(st, st->plane_b, st->fb_id[st->next], 1);
        if (r1 != 0 || r2 != 0) mlog("drm2 legacy flip ret", (i64)r1 * 100 + r2);
    } else {
        struct drm_atomic_req r;
        drm2_req_init(&r);
        drm2_plane_config(st, &r, st->plane_a, st->fb_id[st->next], 0, 0);
        drm2_plane_config(st, &r, st->plane_b, st->fb_id[st->next], 1, 0);
        int ret = drm2_commit(st->fd, &r, 0);
        if (ret != 0) mlog("drm2 commit ret", ret);
    }
    st->cur = st->next;
    st->next = 1 - st->next;
}

/* ---------------- SDE/DRM debug dump ---------------- */
static void fb_debug_dump(int sec) {
    const char *paths[4] = {
        "/mnt/dbg/dri/0/crtc134/status",
        "/mnt/dbg/dri/0/crtc134/fence_status",
        "/mnt/dbg/dri/0/crtc134/state",
        "/mnt/dbg/dri/0/crtc134/fps",
    };
    int fd = open_wr("/mnt/cache/fb-debug.txt");
    if (fd < 0) return;
    char hdr[32]; int hi = 0;
    const char *pre = "=== sec ";
    while (*pre) hdr[hi++] = *pre++;
    char num[16]; int nn = 0; i64 v = sec;
    if (v == 0) num[nn++] = '0';
    while (v > 0) { num[nn++] = '0' + (v % 10); v /= 10; }
    while (nn > 0) hdr[hi++] = num[--nn];
    hdr[hi++] = ' '; hdr[hi++] = '='; hdr[hi++] = '='; hdr[hi++] = '='; hdr[hi++] = '\n';
    sys3(SYS_write, fd, (i64)hdr, hi);
    for (int k = 0; k < 4; k++) {
        int f = open_rd(paths[k]);
        if (f < 0) { sys3(SYS_write, fd, (i64)"<open fail>\n", 12); continue; }
        char b[1024];
        for (;;) {
            i64 n = sys3(SYS_read, f, (i64)b, 1023);
            if (n <= 0) break;
            sys3(SYS_write, fd, (i64)b, n);
        }
        sys3(SYS_write, fd, (i64)"\n", 1);
        sys1(SYS_close, f);
    }
    sys1(SYS_fsync, fd);
    sys1(SYS_close, fd);
}

/* ---------------- H7 process summary (services / zombies) ---------------- */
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

/* ---------------- render one frame ---------------- */
/* diagnostic test pattern: 3 horizontal colour bands with big labels,
 * white border, centre cross and a moving marker (position = sec). */
__attribute__((unused)) static void fb_test_pattern(struct fb_screen *s, int sec) {
    i64 w = s->w, h = s->h;
    fb_fill(s, 0, 0, w, h, 0x00000000);
    fb_fill(s, 0, 0, w, h / 3, 0x00ff0000);            /* TOP red */
    fb_fill(s, 0, h / 3, w, 2 * h / 3, 0x0000ff00);    /* MID green */
    fb_fill(s, 0, 2 * h / 3, w, h, 0x000000ff);        /* BOT blue */
    i64 bw = 24;
    fb_fill(s, 0, 0, w, bw, 0x00ffffff);
    fb_fill(s, 0, h - bw, w, h, 0x00ffffff);
    fb_fill(s, 0, 0, bw, h, 0x00ffffff);
    fb_fill(s, w - bw, 0, w, h, 0x00ffffff);
    int os = s->scale; s->scale = 8;
    fb_text(s, w / 2 - 3 * 8 * 8, h / 6 - 8 * 8, "TOP", 0x00ffffff);
    fb_text(s, w / 2 - 3 * 8 * 8, h / 2 - 8 * 8, "MID", 0x00ffffff);
    fb_text(s, w / 2 - 3 * 8 * 8, 5 * h / 6 - 8 * 8, "BOT", 0x00ffffff);
    s->scale = os;
    /* moving white block (marker) down the left side */
    {
        i64 my = (i64)(sec % 20) * (h / 20);
        fb_fill(s, 40, my, 40 + 160, my + 160, 0x00ffffff);
    }
    /* centre cross */
    fb_fill(s, w / 2 - 4, 0, w / 2 + 4, h, 0x00ffffff);
    fb_fill(s, 0, h / 2 - 4, w, h / 2 + 4, 0x00ffffff);
}

static void fb_render_frame(const struct fb_screen *s, int sec, const char *geo,
                            const struct fb_ps *ps) {
    static char tailbuf[20000];
    i64 n = fb_read_tail(fb_kmsg_path, tailbuf, sizeof(tailbuf));
    fb_collect(tailbuf, n, 1);
    if (g_nlines < 10) fb_collect(tailbuf, n, 0);

    if (sec < SPLASH_SECONDS) {
        fb_splash_draw(s);
        fb_splash_overlay(s, sec, ps->total, ps->alive);
        return;
    }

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

/* ---- G4 OOBE UI (task-23): 4-page interactive first-boot UI ----
 *  self-contained renderer: DRM pages, touch input, auto demo.
 *  Disable at runtime by putting an empty /no-oobe file in the initramfs. */
#include "oobe_ui.h"

/* ---------------- main child ---------------- */
static void fb_screen_child(void) {
    struct fb_screen s;
    struct fb_drm_state2 drm;
    int use_drm = 0;

    if (fb_drm_init2(&drm, &s) == 0) {
        use_drm = 1;
        mlog("drm display ready", 1);
    } else {
        /* fall back to the legacy fb0 (dummy, but keeps snapshot logic valid) */
        sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/fb0", S_IFCHR | 0666, makedev(29, 0));
        int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/fb0", 2, 0, 0, 0);
        if (fd < 0) { mlog("fb0 open fail", fd); return; }
        char vbuf[256]; char fbuf[128];
        for (int i = 0; i < 256; i++) vbuf[i] = 0;
        for (int i = 0; i < 128; i++) fbuf[i] = 0;
        sys4(SYS_ioctl, fd, FBIOGET_VSCREENINFO, (i64)vbuf, 0);
        sys4(SYS_ioctl, fd, FBIOGET_FSCREENINFO, (i64)fbuf, 0);
        i64 xres = fb_rd32(vbuf, 0), yres = fb_rd32(vbuf, 4), bpp = fb_rd32(vbuf, 24);
        i64 line_length = fb_rd32(fbuf, 48);
        i64 smem_len = fb_rd32(fbuf, 24);
        mlog("fb0 xres", xres);
        mlog("fb0 yres", yres);
        mlog("fb0 bpp", bpp);
        mlog("fb0 stride_rep", line_length);
        mlog("fb0 smem_len", smem_len);
        if (xres <= 0 || yres <= 0 || bpp <= 0) { mlog("fb0 bad geo", 0); sys1(SYS_close, fd); return; }
        line_length = xres * 4;
        smem_len = line_length * yres;
        char *mem = (char *)sys6(SYS_mmap, 0, smem_len, FB_PROT_RW, FB_MAP_SHARED, fd, 0);
        if (!mem || (i64)mem == -1) { mlog("fb0 mmap fail", 0); sys1(SYS_close, fd); return; }
        s.mem = mem; s.w = xres; s.h = yres; s.stride = line_length; s.bpp = bpp;
        s.scale = xres >= 1200 ? 2 : 1;
        mlog("fb0 fallback ready", 0);
    }

    char geo[64];
    {
        int gi = fb_u2s(geo, s.w);
        geo[gi++] = 'x';
        gi += fb_u2s(geo + gi, s.h);
        geo[gi++] = 'x';
        gi += fb_u2s(geo + gi, s.bpp);
        if (use_drm) {
            const char *tag = " drm";
            while (*tag) geo[gi++] = *tag++;
        } else {
            const char *tag = " fb0";
            while (*tag) geo[gi++] = *tag++;
        }
        geo[gi] = 0;
    }

    int sec = 0;
    struct fb_ps ps;
    for (i64 k = 0; k < (i64)sizeof(ps); k++) ((char *)&ps)[k] = 0;

    /* G4 OOBE UI: after the DRM display is up, hand the panel to the OOBE
     * renderer (splash -> welcome/language/network/done, touch or auto demo).
     * The log loop below stays as the fallback (also for /no-oobe builds). */
    if (use_drm && open_rd("/no-oobe") < 0) {
        fb_oobe_run(&drm, &s);   /* never returns while the panel is alive */
    }
    for (;;) {
        if (sec == 0 || (sec % 5) == 0) fb_scan_procs(&ps);
        struct fb_screen cur;
        cur.mem = use_drm ? drm.mem[drm.next] : s.mem;
        cur.w = s.w; cur.h = s.h; cur.stride = s.stride; cur.bpp = s.bpp; cur.scale = s.scale;
        fb_render_frame(&cur, sec, geo, &ps);
        if (use_drm) {
            fb_drm_commit2(&drm);
            if ((sec % 5) == 0) fb_debug_dump(sec);
        }
        if (sec == 5 || sec == 30 || sec == 90 || sec == 150 || sec == 240)
            fb_dump_ppm(&cur, fb_snap_path);
        if (sec == 7)
            fb_dump_ppm(&cur, "/cache/h7-bringup/fb-snap-splash.ppm");
        sec++;
        sleep_s(1);
    }
}

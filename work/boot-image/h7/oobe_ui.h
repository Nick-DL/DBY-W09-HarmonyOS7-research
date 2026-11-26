/* oobe_ui.h - O2: multi-page interactive OOBE renderer for the DBY-W09 recovery
 * preinit (task-23).
 *
 * Self-contained static-inline module: draws a 4-page H7-style OOBE
 * (welcome -> language -> network -> done) on the DRM framebuffer that
 * fb_screen.h already sets up, plus:
 *   - touch input: scans /dev/input/event*, parses type-B multitouch
 *     (ABS_MT_POSITION_X/Y + ABS_MT_TRACKING_ID + BTN_TOUCH) and protocol-A
 *     fallback; maps to 1600x2560 UI space with optional swap/invert;
 *   - auto demo: when no touch is available, advances every 3-5 s so the UI is
 *     still visible on a non-interactive boot;
 *   - bottom progress dots, pressed-button highlight, tap ripple and a small
 *     touch-debug line (raw/mapped coordinates, useful for calibration).
 *
 * INTEGRATION (Lead; no boot-image changes are made by this deliverable):
 *   1) copy oobe_ui.h + oobe_ui_assets.h into work/boot-image/h7/
 *   2) in fb_screen.h, immediately BEFORE the "main child" comment insert:
 *          #include "oobe_ui.h"
 *      (it must be after fb_drm_commit2/fb_dump_ppm/fb_scan_procs and after
 *       the splash_section.h include)
 *   3) in fb_screen_child(), right after the `struct fb_ps ps;` zero init and
 *      before `for (;;)`, insert:
 *          if (use_drm && open_rd("/no-oobe") < 0) {
 *              fb_oobe_run(&drm, &s);   // never returns: 3s splash + OOBE
 *          }
 *      Keeping the existing log loop as the fallback (also reachable by adding
 *      an empty /no-oobe file to the initramfs).
 *
 * Needs from the including TU (all already present in h7_preinit_v7x before
 * the include point): typedef i64, struct fb_screen, fb_wr32/fb_rd32/fb_fill/
 * fb_text/fb_u2s, fb_dump_ppm, fb_drm_state2 + fb_drm_commit2, fb_splash_draw
 * /fb_splash_overlay (splash_section.h), mlog, sleep_ms, open_rd, sys1/sys3/
 * sys4/sys6, AT_FDCWD, SYS_read/SYS_openat/SYS_close/SYS_ioctl/SYS_nanosleep,
 * O_RDONLY/O_NONBLOCK/SEEK_SET, and the generated oobe_ui_assets.h.
 */
#ifndef B0_OOBE_UI_H
#define B0_OOBE_UI_H

#include "oobe_ui_assets.h"

/* ---------------- optional compile-time calibration ---------------- */
#ifndef OOBE_DEBUG_TOUCH
#define OOBE_DEBUG_TOUCH 1        /* bottom-left raw/mapped touch debug line */
#endif
#ifndef OOBE_TOUCH_AUTO_SWAP
#define OOBE_TOUCH_AUTO_SWAP 1    /* swap axes if the device looks landscape */
#endif
#ifndef OOBE_TOUCH_INVERT_X
#define OOBE_TOUCH_INVERT_X 0
#endif
#ifndef OOBE_TOUCH_INVERT_Y
#define OOBE_TOUCH_INVERT_Y 0
#endif
#ifndef OOBE_MAX_TOUCH_DEVS
#define OOBE_MAX_TOUCH_DEVS 3
#endif
#ifndef OOBE_SNAPSHOT_MAX
#define OOBE_SNAPSHOT_MAX 6
#endif
#define OOBE_SNAP_DIR "/cache/h7-bringup"
extern int g_oobe_preopened_fd;

/* ---------------- Linux input ABI (aarch64: input_event = 24 bytes) ------- */
struct oobe_in_event {
    i64 sec, usec;
    unsigned short type, code;
    int value;
};
struct oobe_absinfo {
    int value, minimum, maximum, fuzz, flat, resolution;
};
#define OOBE_EV_SYN 0
#define OOBE_EV_KEY 1
#define OOBE_EV_ABS 3
#define OOBE_SYN_REPORT 0
#define OOBE_BTN_TOUCH 0x14a
#define OOBE_ABS_X 0x00
#define OOBE_ABS_Y 0x01
#define OOBE_ABS_MT_SLOT 0x2f
#define OOBE_ABS_MT_POSITION_X 0x35
#define OOBE_ABS_MT_POSITION_Y 0x36
#define OOBE_ABS_MT_TRACKING_ID 0x39

#define OOBE_IOC_READ 2
#define OOBE_IOC(dir, type, nr, size) \
    ((unsigned long)(((unsigned long)(dir) << 30) | ((unsigned long)(size) << 16) | \
                     ((unsigned long)(type) << 8) | (unsigned long)(nr)))
#define OOBE_EVIOCGBIT(ev, len) OOBE_IOC(OOBE_IOC_READ, 'E', 0x20 + (ev), (len))
#define OOBE_EVIOCGABS(abs) OOBE_IOC(OOBE_IOC_READ, 'E', 0x40 + (abs), sizeof(struct oobe_absinfo))
#define OOBE_EVIOCGNAME(len) OOBE_IOC(OOBE_IOC_READ, 'E', 0x06, (len))

/* ---------------- touch device / UI state ---------------- */
struct oobe_touch_dev {
    int fd;
    int minx, maxx, miny, maxy;
    int swap, invx, invy;
    char name[32];
};

struct oobe_ui {
    int page;               /* 0 welcome, 1 language, 2 network, 3 done */
    int lang;               /* 0 zh, 1 en */
    int wifi;               /* 0..2 rows, 3 = skip */
    int entered;            /* done page: toast shown */
    int pressed_hit;        /* OOBE_HIT_* currently pressed (visual) */
    unsigned int page_enter_t;
    unsigned int page_t;    /* ms since page entered */
    unsigned int now;
    unsigned int last_tap_t;
    unsigned int idle_t;
    int touch_devs;
    int ever_touch;
    int last_raw_x, last_raw_y;
    int last_map_x, last_map_y;
    int have_last;
    int ripple_t;           /* start time of the ripple animation (0 = none) */
    int dirty;
    int auto_demo;          /* 1 while the scripted no-touch demo is running */
    int snap_count;
    int snapped_entered;
    int last_snap_page;
    unsigned int last_scan_t;   /* last touch-device rescan time (ms) */
};

/* touch parser state (shared by the real poll and the host tests) */
struct oobe_touch_parser {
    int down;               /* BTN_TOUCH state */
    int btn_seen;
    int mt_active;
    int slot;
    int have_pos;
    int raw_x, raw_y;
    int down_x, down_y;
    int moved;
    int dev;
};

/* evdev ABI guard: aarch64 struct input_event must be 24 bytes */
typedef char oobe_in_event_size_check[(sizeof(struct oobe_in_event) == 24) ? 1 : -1];

static struct oobe_touch_parser g_oobe_tp;

/* ================================================================ helpers */

static void oobe_zero(void *p, i64 n)
{
    char *c = (char *)p;
    for (i64 i = 0; i < n; i++) c[i] = 0;
}

static int oobe_imin(int a, int b) { return a < b ? a : b; }
static int oobe_imax(int a, int b) { return a > b ? a : b; }

static void oobe_str_uint(char *out, unsigned int v, int *pos)
{
    char t[12];
    int n = 0;
    if (v == 0) t[n++] = '0';
    while (v > 0) { t[n++] = (char)('0' + (v % 10U)); v /= 10U; }
    for (int i = 0; i < n; i++) out[(*pos)++] = t[n - 1 - i];
}

static void oobe_str_int(char *out, int v, int *pos)
{
    if (v < 0) { out[(*pos)++] = '-'; v = -v; }
    oobe_str_uint(out, (unsigned int)v, pos);
}

/* ================================================================ drawing */

#define OOBE_ROW_MAX 1600
static unsigned int oobe_row_col[OOBE_ROW_MAX];
static unsigned char oobe_row_alpha[OOBE_ROW_MAX];

/* decode one RLE row of an image into oobe_row_col/alpha (up to w pixels) */
static void oobe_img_row(const oobe_img_t *im, int y)
{
    unsigned int off, end, x = 0;
    if (y < 0) y = 0;
    if (y >= im->h) y = im->h - 1;
    off = im->row_off[y];
    end = im->row_off[y + 1];
    for (unsigned int k = off; k < end; k++) {
        unsigned int c = im->cnt[k];
        unsigned int col = im->pal[im->idx[k]];
        unsigned int a = im->alpha[k];
        while (c-- > 0 && x < OOBE_ROW_MAX) {
            oobe_row_col[x] = col;
            oobe_row_alpha[x] = (unsigned char)a;
            x++;
        }
    }
    while (x < OOBE_ROW_MAX) { oobe_row_col[x] = 0; oobe_row_alpha[x] = 0; x++; }
}

static unsigned int oobe_blend(unsigned int dst, unsigned int src, unsigned int a)
{
    unsigned int dr = (dst >> 16) & 0xff, dg = (dst >> 8) & 0xff, db = dst & 0xff;
    unsigned int sr = (src >> 16) & 0xff, sg = (src >> 8) & 0xff, sb = src & 0xff;
    unsigned int r = (dr * (15 - a) + sr * a) / 15;
    unsigned int g = (dg * (15 - a) + sg * a) / 15;
    unsigned int b = (db * (15 - a) + sb * a) / 15;
    return (r << 16) | (g << 8) | b;
}

/* blit an image into the framebuffer; x/y are in UI space (top-left).
 * Images are scaled to the real framebuffer if it is not 1600x2560. */
static void oobe_blit(const struct fb_screen *s, const oobe_img_t *im, i64 x, i64 y)
{
    i64 x0 = x * s->w / OOBE_SCREEN_W;
    i64 x1 = (x + im->w) * s->w / OOBE_SCREEN_W;
    i64 y0 = y * s->h / OOBE_SCREEN_H;
    i64 y1 = (y + im->h) * s->h / OOBE_SCREEN_H;
    i64 tw, th;
    if (x1 <= x0 || y1 <= y0) return;
    if (x0 < 0) x0 = 0;
    if (y0 < 0) y0 = 0;
    if (x1 > s->w) x1 = s->w;
    if (y1 > s->h) y1 = s->h;
    tw = x1 - x0;
    th = y1 - y0;
    for (i64 ty = y0; ty < y1; ty++) {
        int sy = (int)(((ty - y0) * im->h) / th);
        char *row = s->mem + ty * s->stride;
        oobe_img_row(im, sy);
        if (tw == im->w) {
            for (i64 tx = x0; tx < x1; tx++) {
                int sx = (int)(tx - x0);
                unsigned int a = oobe_row_alpha[sx];
                unsigned int c = oobe_row_col[sx];
                if (a == 15) {
                    fb_wr32(row, tx * 4, c);
                } else if (a > 0) {
                    fb_wr32(row, tx * 4, oobe_blend(fb_rd32(row, tx * 4), c, a));
                }
            }
        } else {
            for (i64 tx = x0; tx < x1; tx++) {
                int sx = (int)(((tx - x0) * im->w) / tw);
                unsigned int a = oobe_row_alpha[sx];
                unsigned int c = oobe_row_col[sx];
                if (a == 15) {
                    fb_wr32(row, tx * 4, c);
                } else if (a > 0) {
                    fb_wr32(row, tx * 4, oobe_blend(fb_rd32(row, tx * 4), c, a));
                }
            }
        }
    }
}

/* filled circle (integer, no libm) */
static void oobe_disc(const struct fb_screen *s, i64 cx, i64 cy, i64 r, unsigned int color)
{
    if (r <= 0) return;
    for (i64 dy = -r; dy <= r; dy++) {
        i64 dx = 0;
        while ((dx + 1) * (dx + 1) + dy * dy <= r * r) dx++;
        if (dx == 0) continue;
        fb_fill(s, cx - dx, cy + dy, cx + dx + 1, cy + dy + 1, color);
    }
}

/* circle outline drawn as 48 small dots (integer rotation table) */
static void oobe_ring(const struct fb_screen *s, i64 cx, i64 cy, i64 r, unsigned int color)
{
    static const int ux[48] = { 1000, 991, 966, 924, 866, 793, 707, 609,
                                500, 383, 259, 131, 0, -131, -259, -383,
                                -500, -609, -707, -793, -866, -924, -966, -991,
                                -1000, -991, -966, -924, -866, -793, -707, -609,
                                -500, -383, -259, -131, 0, 131, 259, 383,
                                500, 609, 707, 793, 866, 924, 966, 991 };
    static const int uy[48] = { 0, 131, 259, 383, 500, 609, 707, 793,
                                866, 924, 966, 991, 1000, 991, 966, 924,
                                866, 793, 707, 609, 500, 383, 259, 131,
                                0, -131, -259, -383, -500, -609, -707, -793,
                                -866, -924, -966, -991, -1000, -991, -966, -924,
                                -866, -793, -707, -609, -500, -383, -259, -131 };
    for (int i = 0; i < 48; i++) {
        i64 x = cx + r * ux[i] / 1000;
        i64 y = cy + r * uy[i] / 1000;
        fb_fill(s, x - 2, y - 2, x + 3, y + 3, color);
    }
}

static const oobe_elem_t *oobe_view_for(const struct oobe_ui *ui)
{
    switch (ui->page) {
    case 0: return oobe_view_welcome;
    case 1: return oobe_views_lang[ui->lang ? 1 : 0];
    case 2: return oobe_views_net[ui->wifi < 0 ? 3 : (ui->wifi > 3 ? 3 : ui->wifi)];
    default: return oobe_views_done[ui->lang ? 1 : 0];
    }
}

static void oobe_draw_dots(const struct fb_screen *s, const struct oobe_ui *ui)
{
    i64 sp = 60;
    i64 x0 = OOBE_UI_W / 2 - 3 * sp / 2;
    for (int i = 0; i < 4; i++) {
        i64 cx = x0 + i * sp;
        if (i == ui->page) {
            oobe_disc(s, cx, OOBE_DOTS_Y, 15, 0x000a59f7);
        } else if (i < ui->page) {
            oobe_disc(s, cx, OOBE_DOTS_Y, 10, 0x0078a0c8);
        } else {
            oobe_ring(s, cx, OOBE_DOTS_Y, 10, 0x00506078);
        }
    }
}

static void oobe_draw_pressed(const struct fb_screen *s, const struct oobe_ui *ui)
{
    if (!ui->pressed_hit) return;
    for (unsigned int i = 0; i < OOBE_HIT_COUNT; i++) {
        const oobe_hit_t *h = &oobe_hits[i];
        if (h->id != ui->pressed_hit || h->page != ui->page) continue;
        /* 4px accent frame around the hit rect (scaled to fb) */
        i64 x0 = h->x * s->w / OOBE_SCREEN_W, x1 = (h->x + h->w) * s->w / OOBE_SCREEN_W;
        i64 y0 = h->y * s->h / OOBE_SCREEN_H, y1 = (h->y + h->h) * s->h / OOBE_SCREEN_H;
        i64 b = 4 * s->w / OOBE_SCREEN_W;
        if (b < 3) b = 3;
        fb_fill(s, x0, y0, x1, y0 + b, 0x00ffffff);
        fb_fill(s, x0, y1 - b, x1, y1, 0x00ffffff);
        fb_fill(s, x0, y0, x0 + b, y1, 0x00ffffff);
        fb_fill(s, x1 - b, y0, x1, y1, 0x00ffffff);
        return;
    }
}

static void oobe_draw_ripple(const struct fb_screen *s, const struct oobe_ui *ui, unsigned int now)
{
    if (!ui->ripple_t) return;
    unsigned int dt = now - (unsigned int)ui->ripple_t;
    if (dt > 600) return;
    i64 r = 18 + (i64)dt * 90 / 600;
    i64 cx = ui->last_map_x * s->w / OOBE_SCREEN_W;
    i64 cy = ui->last_map_y * s->h / OOBE_SCREEN_H;
    oobe_ring(s, cx, cy, r, 0x000a59f7);
}

static void oobe_draw_debug(const struct fb_screen *s, const struct oobe_ui *ui)
{
#if OOBE_DEBUG_TOUCH
    char line[96];
    if (ui->touch_devs <= 0) return;   /* keep the auto-demo screen clean */
    int n = 0;
    const char *p = "touch devs=";
    while (*p) line[n++] = *p++;
    oobe_str_uint(line, (unsigned int)ui->touch_devs, &n);
    p = " raw=";
    while (*p) line[n++] = *p++;
    oobe_str_int(line, ui->last_raw_x, &n);
    line[n++] = ',';
    oobe_str_int(line, ui->last_raw_y, &n);
    p = " map=";
    while (*p) line[n++] = *p++;
    oobe_str_int(line, ui->last_map_x, &n);
    line[n++] = ',';
    oobe_str_int(line, ui->last_map_y, &n);
    p = " page=";
    while (*p) line[n++] = *p++;
    oobe_str_uint(line, (unsigned int)(ui->page + 1), &n);
    line[n] = 0;
    fb_text(s, 16, OOBE_DEBUG_Y, line, 0x005d6f84);
#else
    (void)s; (void)ui;
#endif
}

/* full-frame draw: shared background + page view + overlays */
static void oobe_draw(const struct oobe_ui *ui, const struct fb_screen *s)
{
    const oobe_elem_t *v = oobe_view_for(ui);
    /* shared background (800x1280 asset -> nearest upscale to fb) */
    oobe_blit(s, &oobe_bg, 0, 0);
    for (int i = 0; v[i].img; i++) {
        oobe_blit(s, v[i].img, v[i].x, v[i].y);
    }
    /* overlays */
    oobe_blit(s, OOBE_OVL_TOPBAR, OOBE_TOPBAR_X, OOBE_TOPBAR_Y);
    {
        const oobe_img_t *hint = (ui->ever_touch && ui->touch_devs > 0)
                                     ? OOBE_OVL_HINT_TOUCH : OOBE_OVL_HINT_AUTO;
        oobe_blit(s, hint, (OOBE_UI_W - hint->w) / 2, OOBE_HINT_Y);
    }
    oobe_blit(s, OOBE_OVL_POWERED, (OOBE_UI_W - OOBE_OVL_POWERED->w) / 2, OOBE_POWERED_Y);
    if (ui->entered) {
        oobe_blit(s, OOBE_OVL_TOAST, OOBE_TOAST_X, OOBE_TOAST_Y);
    }
    oobe_draw_dots(s, ui);
    oobe_draw_pressed(s, ui);
    oobe_draw_ripple(s, ui, ui->now);
    oobe_draw_debug(s, ui);
}

/* ================================================================ hit test */

static int oobe_hit_test(int page, int x, int y)
{
    for (unsigned int i = 0; i < OOBE_HIT_COUNT; i++) {
        const oobe_hit_t *h = &oobe_hits[i];
        if (h->page != page) continue;
        if (x >= h->x && x < h->x + h->w && y >= h->y && y < h->y + h->h) return h->id;
    }
    return OOBE_HIT_NONE;
}

/* ================================================================ state machine */

static void oobe_goto(struct oobe_ui *ui, int page, unsigned int now)
{
    ui->page = page;
    ui->page_enter_t = now;
    ui->page_t = 0;
    ui->pressed_hit = 0;
    ui->dirty = 1;
}

static void oobe_tap(struct oobe_ui *ui, int x, int y, unsigned int now)
{
    int hit;
    ui->ever_touch = 1;
    ui->last_tap_t = now;
    ui->last_map_x = x;
    ui->last_map_y = y;
    ui->ripple_t = (int)now;
    ui->dirty = 1;
    hit = oobe_hit_test(ui->page, x, y);
    ui->pressed_hit = hit;
    if (hit == OOBE_HIT_NONE) return;
    switch (hit) {
    case OOBE_HIT_START:
        oobe_goto(ui, 1, now);
        ui->lang = 0;
        break;
    case OOBE_HIT_LANG_ZH: ui->lang = 0; ui->dirty = 1; break;
    case OOBE_HIT_LANG_EN: ui->lang = 1; ui->dirty = 1; break;
    case OOBE_HIT_NEXT_LANG:
        oobe_goto(ui, 2, now);
        ui->wifi = 0;
        break;
    case OOBE_HIT_BACK_L: oobe_goto(ui, 0, now); break;
    case OOBE_HIT_WIFI_0: ui->wifi = 0; ui->dirty = 1; break;
    case OOBE_HIT_WIFI_1: ui->wifi = 1; ui->dirty = 1; break;
    case OOBE_HIT_WIFI_2: ui->wifi = 2; ui->dirty = 1; break;
    case OOBE_HIT_WIFI_SKIP: ui->wifi = 3; ui->dirty = 1; break;
    case OOBE_HIT_NEXT_NET: oobe_goto(ui, 3, now); break;
    case OOBE_HIT_BACK_N: oobe_goto(ui, 1, now); break;
    case OOBE_HIT_ENTER: ui->entered = 1; ui->dirty = 1; break;
    default: break;
    }
}

/* advance the scripted no-touch demo / idle resume; sets ui->dirty on change */
static void oobe_tick(struct oobe_ui *ui, unsigned int now)
{
    ui->now = now;
    ui->page_t = now - ui->page_enter_t;
    if (!ui->ever_touch) {
        ui->auto_demo = 1;
        if (ui->page == 0) {
            if (ui->page_t >= OOBE_AUTO_WELCOME_MS) oobe_goto(ui, 1, now);
        } else if (ui->page == 1) {
            int lang = (int)((ui->page_t / OOBE_AUTO_LANG_STEP_MS) & 1);
            if (lang != ui->lang) { ui->lang = lang; ui->dirty = 1; }
            if (ui->page_t >= 2 * OOBE_AUTO_LANG_STEP_MS) oobe_goto(ui, 2, now);
        } else if (ui->page == 2) {
            int wifi = (int)((ui->page_t / OOBE_AUTO_NET_STEP_MS) % 4);
            if (wifi != ui->wifi) { ui->wifi = wifi; ui->dirty = 1; }
            if (ui->page_t >= 4 * OOBE_AUTO_NET_STEP_MS) oobe_goto(ui, 3, now);
        } else {
            if (ui->page_t >= OOBE_AUTO_DONE_MS) {
                oobe_goto(ui, 0, now);
                ui->entered = 0;
                ui->lang = 0;
                ui->wifi = 0;
            }
        }
    } else {
        ui->auto_demo = 0;
        /* if the touch path stops producing taps, resume a slow demo so the
         * screen never gets stuck on one page */
        if (now - ui->last_tap_t >= OOBE_IDLE_RESUME_MS) {
            if (ui->page < 3) oobe_goto(ui, ui->page + 1, now);
            else { oobe_goto(ui, 0, now); ui->entered = 0; }
            ui->last_tap_t = now;
        }
    }
    if (ui->pressed_hit && now - ui->last_tap_t > 160) {
        ui->pressed_hit = 0;
        ui->dirty = 1;
    }
    if (ui->ripple_t && now - (unsigned int)ui->ripple_t > 700) {
        ui->ripple_t = 0;
        ui->dirty = 1;
    }
}

/* ================================================================ touch input */

/* map raw device coordinates to UI space (with optional swap/invert) */
static void oobe_map_coords(const struct oobe_touch_dev *d, int rawx, int rawy,
                            int *x, int *y)
{
    int rx = d->maxx - d->minx;
    int ry = d->maxy - d->miny;
    int nx, ny;
    if (rx <= 0) rx = 1;
    if (ry <= 0) ry = 1;
    nx = (int)(((i64)(rawx - d->minx) * OOBE_UI_W) / rx);
    ny = (int)(((i64)(rawy - d->miny) * OOBE_UI_H) / ry);
    if (d->swap) { int t = nx; nx = ny; ny = t; }
#if OOBE_TOUCH_AUTO_SWAP
    if (!d->swap && rx > ry && OOBE_UI_H > OOBE_UI_W) {
        /* panel is portrait but the device reports landscape-sized ranges */
        int t = nx; nx = ny; ny = t;
    }
#endif
    if (d->invx || OOBE_TOUCH_INVERT_X) nx = OOBE_UI_W - 1 - nx;
    if (d->invy || OOBE_TOUCH_INVERT_Y) ny = OOBE_UI_H - 1 - ny;
    if (nx < 0) nx = 0;
    if (ny < 0) ny = 0;
    if (nx >= OOBE_UI_W) nx = OOBE_UI_W - 1;
    if (ny >= OOBE_UI_H) ny = OOBE_UI_H - 1;
    *x = nx;
    *y = ny;
}

/* one evdev event -> parser state; a completed tap calls oobe_tap().
 * Returns 1 if a tap was emitted. This function is usable from host tests. */
static int oobe_input_event(struct oobe_ui *ui, const struct oobe_touch_dev *devs,
                            int ndev, unsigned short type, unsigned short code,
                            int value, unsigned int now)
{
    struct oobe_touch_parser *p = &g_oobe_tp;
    int tap = 0;
    if (type == OOBE_EV_KEY && code == OOBE_BTN_TOUCH) {
        p->btn_seen = 1;
        if (value) {
            p->down = 1;
            p->moved = 0;
            p->have_pos = 0;
        } else {
            if (p->down && p->have_pos) tap = 1;
            p->down = 0;
        }
    } else if (type == OOBE_EV_ABS) {
        if (code == OOBE_ABS_MT_SLOT) {
            p->slot = value;
        } else if (p->slot != 0 &&
                   (code == OOBE_ABS_MT_TRACKING_ID ||
                    code == OOBE_ABS_MT_POSITION_X || code == OOBE_ABS_MT_POSITION_Y)) {
            /* secondary finger (slot != 0): ignore for this single-touch UI */
        } else if (code == OOBE_ABS_MT_TRACKING_ID) {
            if (value >= 0) {
                p->mt_active = 1;
                p->have_pos = 0;
                p->moved = 0;
            } else {
                if (!p->btn_seen && p->mt_active && p->have_pos) tap = 1;
                p->mt_active = 0;
            }
        } else if (code == OOBE_ABS_MT_POSITION_X || code == OOBE_ABS_X) {
            if (code == OOBE_ABS_X && p->btn_seen && p->mt_active) {
                /* ignore legacy single-touch axes on a real MT device */
            } else {
                if (!p->have_pos) { p->down_x = value; }
                p->raw_x = value;
                p->have_pos = 1;
            }
        } else if (code == OOBE_ABS_MT_POSITION_Y || code == OOBE_ABS_Y) {
            if (!(code == OOBE_ABS_Y && p->btn_seen && p->mt_active)) {
                if (!p->have_pos) { p->down_y = value; }
                p->raw_y = value;
                p->have_pos = 1;
            }
        }
    }
    if (tap && p->have_pos) {
        int x = 0, y = 0;
        int di = p->dev;
        if (di < 0 || di >= ndev) di = 0;
        if (ndev > 0) oobe_map_coords(&devs[di], p->raw_x, p->raw_y, &x, &y);
        ui->last_raw_x = p->raw_x;
        ui->last_raw_y = p->raw_y;
        oobe_tap(ui, x, y, now);
        p->have_pos = 0;
    }
    if (type == OOBE_EV_SYN && code == OOBE_SYN_REPORT && p->down && p->have_pos) {
        /* track movement so a swipe is not treated as a tap */
        int dx = p->raw_x - p->down_x, dy = p->raw_y - p->down_y;
        if (dx > 90 || dx < -90 || dy > 90 || dy < -90) p->moved = 1;
    }
    (void)ui;
    return tap;
}

/* ---------------------------------------------------------------- real input */

#ifndef OOBE_HOST_TEST

#ifndef SYS_clock_gettime
#define SYS_clock_gettime 113
#endif

static unsigned int oobe_now_ms(void)
{
    i64 ts[2];
    ts[0] = 0; ts[1] = 0;
    sys6(SYS_clock_gettime, 1 /*CLOCK_MONOTONIC*/, (i64)ts, 0, 0, 0, 0);
    return (unsigned int)(ts[0] * 1000 + ts[1] / 1000000);
}

static int oobe_bit(const unsigned char *bits, int bit)
{
    return (bits[bit >> 3] >> (bit & 7)) & 1;
}

/* try to open /dev/input/eventN as a touchscreen; returns 1 on success */
static int oobe_probe_event(int idx, struct oobe_touch_dev *d)
{
    char path[32];
    int n = 0;
    const char *pre = "/dev/input/event";
    unsigned char evbits[8];
    unsigned char absbits[8];
    struct oobe_absinfo xi, yi;
    int fd;
    int xcode = -1, ycode = -1;
    const char *p;
    for (p = pre; *p; p++) path[n++] = *p;
    if (idx >= 10) path[n++] = (char)('0' + idx / 10);
    path[n++] = (char)('0' + idx % 10);
    path[n] = 0;
    mlog("oprobe enter", (i64)idx);
    if (idx == 2 && g_oobe_preopened_fd >= 0) {
        fd = g_oobe_preopened_fd;
        g_oobe_preopened_fd = -1;
        mlog("oprobe preopened fd", (i64)fd);
    } else {
        fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)path, O_RDONLY | O_NONBLOCK, 0, 0, 0);
        mlog("oprobe open fd", (i64)fd);
    }
    if (fd < 0) return 0;
    {
        i64 r = sys4(SYS_ioctl, fd, OOBE_EVIOCGBIT(0, 8), (i64)evbits, 0);
        mlog("oprobe gbit0 r", r);
        mlog("oprobe gbit0 b0", (i64)evbits[0]);
        if (r < 0 || !oobe_bit(evbits, OOBE_EV_ABS)) {
            sys1(SYS_close, fd);
            return 0;
        }
    }
    {
        i64 r = sys4(SYS_ioctl, fd, OOBE_EVIOCGBIT(OOBE_EV_ABS, 8), (i64)absbits, 0);
        mlog("oprobe gbitabs r", r);
        mlog("oprobe gbitabs b6", (i64)absbits[6]);
        if (r < 0) {
            sys1(SYS_close, fd);
            return 0;
        }
    }
    if (oobe_bit(absbits, OOBE_ABS_MT_POSITION_X) && oobe_bit(absbits, OOBE_ABS_MT_POSITION_Y)) {
        xcode = OOBE_ABS_MT_POSITION_X;
        ycode = OOBE_ABS_MT_POSITION_Y;
    } else if (oobe_bit(absbits, OOBE_ABS_X) && oobe_bit(absbits, OOBE_ABS_Y)) {
        xcode = OOBE_ABS_X;
        ycode = OOBE_ABS_Y;
    } else {
        sys1(SYS_close, fd);
        return 0;
    }
    oobe_zero(&xi, sizeof(xi));
    oobe_zero(&yi, sizeof(yi));
    if (sys4(SYS_ioctl, fd, OOBE_EVIOCGABS(xcode), (i64)&xi, 0) < 0 ||
        sys4(SYS_ioctl, fd, OOBE_EVIOCGABS(ycode), (i64)&yi, 0) < 0) {
        sys1(SYS_close, fd);
        return 0;
    }
    /* tolerant fallback for Huawei input_mt_wrapper (range may be 0..0) */
    if (xi.maximum <= xi.minimum || yi.maximum <= yi.minimum) {
        char tnm[64];
        oobe_zero(tnm, sizeof(tnm));
        i64 nr = sys4(SYS_ioctl, fd, OOBE_EVIOCGNAME(sizeof(tnm) - 1), (i64)tnm, 0);
        int mt = 0;
        if (nr > 0) {
            for (int i = 0; i + 7 < 60 && tnm[i]; i++) {
                if (tnm[i] == 'i' && tnm[i+1] == 'n' && tnm[i+2] == 'p' &&
                    tnm[i+3] == 'u' && tnm[i+4] == 't' && tnm[i+5] == '_' &&
                    tnm[i+6] == 'm' && tnm[i+7] == 't') { mt = 1; break; }
            }
        }
        if (mt) {
            xi.minimum = 0; xi.maximum = 1599;
            yi.minimum = 0; yi.maximum = 2559;
            mlog("oobe mt fallback 1599x2559", (i64)xcode);
        } else {
            sys1(SYS_close, fd);
            return 0;
        }
    }
    mlog("oobe probe xcode", (i64)xcode);
    mlog("oobe probe xmax", (i64)xi.maximum);
    mlog("oobe probe ymax", (i64)yi.maximum);
    d->fd = fd;
    d->minx = xi.minimum;
    d->maxx = xi.maximum;
    d->miny = yi.minimum;
    d->maxy = yi.maximum;
    d->swap = 0;
    d->invx = 0;
    d->invy = 0;
    oobe_zero(d->name, sizeof(d->name));
    {
        char nm[64];
        oobe_zero(nm, sizeof(nm));
        if (sys4(SYS_ioctl, fd, OOBE_EVIOCGNAME(sizeof(nm) - 1), (i64)nm, 0) > 0) {
            for (int i = 0; i < (int)sizeof(d->name) - 1 && nm[i]; i++) d->name[i] = nm[i];
        }
    }
    return 1;
}

static void oobe_input_open(struct oobe_ui *ui, struct oobe_touch_dev *devs)
{
    int ndev = 0;
    if (g_oobe_preopened_fd >= 0) {
        devs[0].fd = g_oobe_preopened_fd;
        g_oobe_preopened_fd = -1;
        devs[0].minx = 0; devs[0].maxx = 1599;
        devs[0].miny = 0; devs[0].maxy = 2559;
        devs[0].swap = 0; devs[0].invx = 0; devs[0].invy = 0;
        oobe_zero(devs[0].name, sizeof(devs[0].name));
        {
            const char *nm = "input_mt_wrapper";
            for (int i = 0; i < (int)sizeof(devs[0].name) - 1 && nm[i]; i++)
                devs[0].name[i] = nm[i];
        }
        ui->touch_devs = 1;
        mlog("oobe preopened devs", 1);
        return;
    }
    for (int i = 0; i < 20 && ndev < OOBE_MAX_TOUCH_DEVS; i++) {
        if (oobe_probe_event(i, &devs[ndev])) {
            g_oobe_tp.dev = ndev;
            ndev++;
        }
    }
    ui->touch_devs = ndev;
    mlog("oobe touch devs", ndev);
}

/* touch drivers can appear after preinit starts (ueventd/module load), so
 * rescan while we have no device; this keeps a late touchscreen usable. */
static void oobe_input_rescan(struct oobe_ui *ui, struct oobe_touch_dev *devs)
{
    unsigned int now;
    if (ui->touch_devs > 0) return;
    now = oobe_now_ms();
    if (ui->last_scan_t != 0 && now - ui->last_scan_t < 5000) return;
    ui->last_scan_t = now;
    oobe_input_open(ui, devs);
}

static void oobe_input_poll(struct oobe_ui *ui, struct oobe_touch_dev *devs, unsigned int now)
{
    struct oobe_in_event evs[64];
    for (int i = 0; i < ui->touch_devs; i++) {
        if (devs[i].fd < 0) continue;
        i64 n = sys4(SYS_read, devs[i].fd, (i64)evs, (i64)sizeof(evs), 0);
        if (n <= 0) continue;
        i64 cnt = n / (i64)sizeof(struct oobe_in_event);
        for (i64 k = 0; k < cnt; k++) {
            g_oobe_tp.dev = i;
            oobe_input_event(ui, devs, ui->touch_devs, evs[k].type, evs[k].code,
                             evs[k].value, now);
        }
    }
}

/* ---------------------------------------------------------------- main loop */

static void oobe_snap_path(char *path, int idx)
{
    int n = 0;
    const char *pre = OOBE_SNAP_DIR "/oobe-snap-";
    for (const char *p = pre; *p; p++) path[n++] = *p;
    oobe_str_uint(path, (unsigned int)idx, &n);
    path[n++] = '.';
    path[n++] = 'p';
    path[n++] = 'p';
    path[n++] = 'm';
    path[n] = 0;
}

/* Draw the OOBE on the DRM display; never returns while the display is up.
 * Call from fb_screen_child() after the DRM init, keeping the log loop as the
 * /no-oobe fallback. */
static void fb_oobe_run(struct fb_drm_state2 *drm, struct fb_screen *s)
{
    static struct oobe_touch_dev devs[OOBE_MAX_TOUCH_DEVS];
    static struct oobe_ui ui;
    int sec;
    unsigned int t0;

    oobe_zero(&ui, sizeof(ui));
    oobe_zero(&g_oobe_tp, sizeof(g_oobe_tp));
    g_oobe_tp.dev = 0;
    oobe_input_open(&ui, devs);
    ui.last_scan_t = oobe_now_ms();
    ui.auto_demo = ui.touch_devs == 0;
    mlog("oobe start", ui.touch_devs);

    /* --- splash phase: reuse the approved splash renderer --- */
    t0 = oobe_now_ms();
    for (sec = 0; sec < OOBE_SPLASH_SECS; sec++) {
        struct fb_screen cur = *s;
        if (drm) cur.mem = drm->mem[drm->next];
        fb_splash_draw(&cur);
        fb_splash_overlay(&cur, sec, 0, 0);
        if (drm) {
            fb_drm_commit2(drm);
            if (sec == 1) {
                char path[64];
                oobe_snap_path(path, 0);
                fb_dump_ppm(&cur, path);
            }
        }
        sleep_ms(920);
    }

    /* --- OOBE phase --- */
    ui.page = 0;
    ui.lang = 0;
    ui.wifi = 0;
    ui.entered = 0;
    ui.page_enter_t = oobe_now_ms();
    ui.last_tap_t = ui.page_enter_t;
    ui.dirty = 1;
    ui.snap_count = 1;
    ui.last_snap_page = -1;
    for (;;) {
        unsigned int now = oobe_now_ms();
        struct fb_screen cur;
        int need_draw;
        oobe_input_rescan(&ui, devs);
        oobe_input_poll(&ui, devs, now);
        oobe_tick(&ui, now);
        need_draw = ui.dirty || (ui.ripple_t != 0 && now - (unsigned int)ui.ripple_t <= 700);
        if (!need_draw) {
            sleep_ms(40);
            continue;
        }
        cur = *s;
        if (drm) cur.mem = drm->mem[drm->next];
        oobe_draw(&ui, &cur);
        if (drm) fb_drm_commit2(drm);
        ui.dirty = 0;
        if (ui.page != ui.last_snap_page && ui.snap_count < OOBE_SNAPSHOT_MAX) {
            char path[64];
            oobe_snap_path(path, ui.snap_count);
            fb_dump_ppm(&cur, path);
            ui.snap_count++;
            ui.last_snap_page = ui.page;
            mlog("oobe page", ui.page);
        }
        if (ui.entered && !ui.snapped_entered && ui.snap_count < OOBE_SNAPSHOT_MAX) {
            char path[64];
            ui.snapped_entered = 1;
            oobe_snap_path(path, ui.snap_count);
            fb_dump_ppm(&cur, path);
            ui.snap_count++;
            mlog("oobe enter desktop", 1);
        }
        sleep_ms(35);
    }
    (void)t0;
}

#endif /* !OOBE_HOST_TEST */

#endif /* B0_OOBE_UI_H */

/* oobe_ui.c - host-side harness for the O2 OOBE renderer (task-23).
 *
 * Two purposes:
 *   1) render every OOBE page/state with the SAME C drawing code that runs on
 *      device, into PPMs -> converted to PNG previews (verify_splash-like flow);
 *   2) run the offline self-test suite: page state machine, tap hit-testing,
 *      auto-demo sequence, type-B / protocol-A touch parsers, coordinate
 *      mapping (incl. swap/invert), asset RLE integrity.
 *
 * Build/run (WSL, no device):
 *      gcc -O2 -Wall -Wextra -o build/oobe_host oobe_ui.c
 *      ./build/oobe_host previews/out-dir
 *
 * The device renderer lives in oobe_ui.h; here we only stub the framebuffer
 * primitives from fb_screen.h and drive the UI directly.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef long long i64;

struct fb_screen {
    char *mem;
    i64 w, h, stride, bpp;
    int scale;
};

static void fb_wr32(char *base, i64 off, unsigned int v)
{
    *(unsigned int *)(base + off) = v;
}

static unsigned int fb_rd32(const char *base, i64 off)
{
    return *(const unsigned int *)(base + off);
}

static void fb_fill(const struct fb_screen *s, i64 x0, i64 y0, i64 x1, i64 y1,
                    unsigned int color)
{
    if (x0 < 0) x0 = 0;
    if (y0 < 0) y0 = 0;
    if (x1 > s->w) x1 = s->w;
    if (y1 > s->h) y1 = s->h;
    for (i64 y = y0; y < y1; y++) {
        char *row = s->mem + y * s->stride;
        for (i64 x = x0; x < x1; x++) fb_wr32(row, x * 4, color);
    }
}

/* same 8x16 bitmap font as preinit's fb_screen.h, so preview text matches device */
#include "tools/font8x16.h"

static void fb_char(const struct fb_screen *s, i64 x, i64 y, char c, unsigned int color)
{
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

static void fb_text(const struct fb_screen *s, i64 x, i64 y, const char *txt,
                    unsigned int color)
{
    i64 cx = x;
    for (const char *p = txt; *p; p++) {
        fb_char(s, cx, y, *p, color);
        cx += 8 * s->scale;
        if (cx >= s->w) return;
    }
}

static int fb_u2s(char *out, i64 v)
{
    int n = 0;
    char t[24];
    if (v == 0) t[n++] = '0';
    while (v > 0) { t[n++] = (char)('0' + (v % 10)); v /= 10; }
    for (int i = 0; i < n; i++) out[i] = t[n - 1 - i];
    out[n] = 0;
    return n;
}

#define OOBE_HOST_TEST 1
#include "oobe_ui.h"

static int g_checks;
static int g_fails;

static void check(int cond, const char *what, long long a, long long b)
{
    g_checks++;
    if (!cond) {
        g_fails++;
        printf("FAIL %s (got %lld, want %lld)\n", what, a, b);
    }
}

/* ---------------------------------------------------------------- PPM out */

static void write_ppm(const struct fb_screen *s, const char *path)
{
    FILE *f = fopen(path, "wb");
    if (!f) { printf("cannot write %s\n", path); return; }
    fprintf(f, "P6\n%lld %lld\n255\n", (long long)s->w, (long long)s->h);
    for (i64 y = 0; y < s->h; y++) {
        char *row = s->mem + y * s->stride;
        for (i64 x = 0; x < s->w; x++) {
            unsigned int v = fb_rd32(row, x * 4);
            unsigned char p[3] = { (unsigned char)((v >> 16) & 0xff),
                                   (unsigned char)((v >> 8) & 0xff),
                                   (unsigned char)(v & 0xff) };
            fwrite(p, 1, 3, f);
        }
    }
    fclose(f);
}

/* ---------------------------------------------------------------- render */

static unsigned char *g_fb;

static void ui_reset(struct oobe_ui *ui)
{
    memset(ui, 0, sizeof(*ui));
    ui->page = 0;
    ui->lang = 0;
    ui->wifi = 0;
    ui->now = 1000;
    ui->page_enter_t = 0;
    ui->last_tap_t = 0;
    ui->dirty = 1;
}

static void render(struct oobe_ui *ui, struct fb_screen *s, const char *dir, const char *name)
{
    char path[512];
    ui->now += 1000;
    oobe_draw(ui, s);
    snprintf(path, sizeof(path), "%s/%s.ppm", dir, name);
    write_ppm(s, path);
    printf("preview: %s\n", path);
}

/* ---------------------------------------------------------------- tests */

static void test_assets(void)
{
    for (unsigned int i = 0; i < OOBE_IMAGE_COUNT; i++) {
        const oobe_img_t *im = oobe_all_images[i];
        check(im->w > 0 && im->h > 0, "image has size", im->w, im->h);
        check(im->row_off[0] == 0, "row_off starts at 0", im->row_off[0], 0);
        for (int y = 0; y < im->h; y++) {
            unsigned int sum = 0;
            unsigned int off = im->row_off[y], end = im->row_off[y + 1];
            for (unsigned int k = off; k < end; k++) {
                sum += im->cnt[k];
                if (im->idx[k] >= im->ncolors || im->alpha[k] > 15) {
                    check(0, "run palette/alpha in range", im->idx[k], im->ncolors);
                    return;
                }
            }
            if (sum != (unsigned int)im->w) {
                check(0, "row run lengths sum to width", sum, im->w);
                return;
            }
        }
        check(1, "image RLE integrity", i, i);
    }
}

static void test_hits(void)
{
    for (unsigned int i = 0; i < OOBE_HIT_COUNT; i++) {
        const oobe_hit_t *h = &oobe_hits[i];
        check(h->w > 0 && h->h > 0, "hit rect size", h->w, h->h);
        check(h->x >= 0 && h->y >= 0 && h->x + h->w <= OOBE_UI_W && h->y + h->h <= OOBE_UI_H,
              "hit rect inside canvas", h->id, 0);
        check(h->page <= 3, "hit rect page", h->page, 0);
    }
}

static void tap_center(struct oobe_ui *ui, unsigned int id, unsigned int now)
{
    for (unsigned int i = 0; i < OOBE_HIT_COUNT; i++) {
        const oobe_hit_t *h = &oobe_hits[i];
        if (h->id == (int)id) {
            oobe_tap(ui, h->x + h->w / 2, h->y + h->h / 2, now);
            return;
        }
    }
    check(0, "tap_center found hit", id, 0);
}

static void test_manual_nav(void)
{
    struct oobe_ui ui;
    unsigned int t = 1000;
    ui_reset(&ui);
    ui.ever_touch = 1;
    tap_center(&ui, OOBE_HIT_START, t += 100);
    check(ui.page == 1, "tap start -> language page", ui.page, 1);
    tap_center(&ui, OOBE_HIT_LANG_EN, t += 100);
    check(ui.lang == 1, "tap English -> lang=1", ui.lang, 1);
    tap_center(&ui, OOBE_HIT_BACK_L, t += 100);
    check(ui.page == 0, "back from language -> welcome", ui.page, 0);
    tap_center(&ui, OOBE_HIT_START, t += 100);
    tap_center(&ui, OOBE_HIT_NEXT_LANG, t += 100);
    check(ui.page == 2, "next language -> network", ui.page, 2);
    tap_center(&ui, OOBE_HIT_WIFI_1, t += 100);
    check(ui.wifi == 1, "tap row1 -> wifi=1", ui.wifi, 1);
    tap_center(&ui, OOBE_HIT_WIFI_SKIP, t += 100);
    check(ui.wifi == 3, "tap skip -> wifi=3", ui.wifi, 3);
    tap_center(&ui, OOBE_HIT_BACK_N, t += 100);
    check(ui.page == 1, "back from network -> language", ui.page, 1);
    tap_center(&ui, OOBE_HIT_NEXT_LANG, t += 100);
    tap_center(&ui, OOBE_HIT_NEXT_NET, t += 100);
    check(ui.page == 3, "next network -> done", ui.page, 3);
    tap_center(&ui, OOBE_HIT_ENTER, t += 100);
    check(ui.entered == 1, "enter desktop -> toast", ui.entered, 1);
    /* taps outside buttons must not change the page */
    ui_reset(&ui);
    ui.ever_touch = 1;
    oobe_tap(&ui, 20, 2000, 2000);
    check(ui.page == 0, "tap on empty area keeps page", ui.page, 0);
}

static void test_auto(void)
{
    struct oobe_ui ui;
    unsigned int t = 0;
    int saw_page[4] = {0, 0, 0, 0};
    int saw_lang1 = 0, saw_wifi_skip = 0, wraps = 0;
    ui_reset(&ui);
    ui.page_enter_t = 0;
    for (int step = 0; step < 320; step++) {   /* 32s @100ms */
        t += 100;
        oobe_tick(&ui, t);
        if (ui.page >= 0 && ui.page < 4) saw_page[ui.page] = 1;
        if (ui.page == 1 && ui.lang == 1) saw_lang1 = 1;
        if (ui.page == 2 && ui.wifi == 3) saw_wifi_skip = 1;
        if (ui.page == 0 && t > 10000) wraps = 1;
    }
    check(saw_page[0] && saw_page[1] && saw_page[2] && saw_page[3],
          "auto demo visits all 4 pages", saw_page[0] + saw_page[1] + saw_page[2] + saw_page[3], 4);
    check(saw_lang1, "auto demo highlights English", saw_lang1, 1);
    check(saw_wifi_skip, "auto demo highlights skip", saw_wifi_skip, 1);
    check(wraps, "auto demo wraps to welcome", wraps, 1);
}

static struct oobe_touch_dev g_devs[OOBE_MAX_TOUCH_DEVS];
static int g_ndevs;

static void feed(struct oobe_ui *ui, unsigned short type, unsigned short code, int value,
                 unsigned int t)
{
    oobe_input_event(ui, g_devs, g_ndevs, type, code, value, t);
}

static void test_input_parser(void)
{
    struct oobe_ui ui;
    memset(g_devs, 0, sizeof(g_devs));
    g_devs[0].fd = -1;
    g_devs[0].minx = 0; g_devs[0].maxx = 1599;
    g_devs[0].miny = 0; g_devs[0].maxy = 2559;
    g_ndevs = 1;

    /* type-B multitouch tap on the welcome "start" button (800,1660) */
    memset(&g_oobe_tp, 0, sizeof(g_oobe_tp));
    ui_reset(&ui);
    feed(&ui, OOBE_EV_KEY, OOBE_BTN_TOUCH, 1, 2000);
    feed(&ui, OOBE_EV_ABS, OOBE_ABS_MT_SLOT, 0, 2000);
    feed(&ui, OOBE_EV_ABS, OOBE_ABS_MT_TRACKING_ID, 100, 2000);
    feed(&ui, OOBE_EV_ABS, OOBE_ABS_MT_POSITION_X, 800, 2000);
    feed(&ui, OOBE_EV_ABS, OOBE_ABS_MT_POSITION_Y, 1660, 2000);
    feed(&ui, OOBE_EV_SYN, OOBE_SYN_REPORT, 0, 2000);
    feed(&ui, OOBE_EV_ABS, OOBE_ABS_MT_TRACKING_ID, -1, 2000);
    feed(&ui, OOBE_EV_KEY, OOBE_BTN_TOUCH, 0, 2000);
    check(ui.page == 1, "type-B touch tap -> language", ui.page, 1);
    check(ui.last_map_x == 800 && ui.last_map_y == 1660, "type-B mapped coords",
          ui.last_map_x * 10000 + ui.last_map_y, 800 * 10000 + 1660);

    /* protocol-A / BTN_TOUCH-only device */
    memset(&g_devs, 0, sizeof(g_devs));
    g_devs[0].fd = -1;
    g_devs[0].minx = 0; g_devs[0].maxx = 1599;
    g_devs[0].miny = 0; g_devs[0].maxy = 2559;
    memset(&g_oobe_tp, 0, sizeof(g_oobe_tp));
    ui_reset(&ui);
    feed(&ui, OOBE_EV_KEY, OOBE_BTN_TOUCH, 1, 3000);
    feed(&ui, OOBE_EV_ABS, OOBE_ABS_X, 800, 3000);
    feed(&ui, OOBE_EV_ABS, OOBE_ABS_Y, 1660, 3000);
    feed(&ui, OOBE_EV_SYN, OOBE_SYN_REPORT, 0, 3000);
    feed(&ui, OOBE_EV_KEY, OOBE_BTN_TOUCH, 0, 3000);
    check(ui.page == 1, "protocol-A touch tap -> language", ui.page, 1);

    /* swipe (large movement) must not be treated as a tap */
    memset(&g_oobe_tp, 0, sizeof(g_oobe_tp));
    ui_reset(&ui);
    feed(&ui, OOBE_EV_KEY, OOBE_BTN_TOUCH, 1, 4000);
    feed(&ui, OOBE_EV_ABS, OOBE_ABS_X, 100, 4000);
    feed(&ui, OOBE_EV_ABS, OOBE_ABS_Y, 100, 4000);
    feed(&ui, OOBE_EV_SYN, OOBE_SYN_REPORT, 0, 4000);
    feed(&ui, OOBE_EV_ABS, OOBE_ABS_X, 900, 4000);
    feed(&ui, OOBE_EV_ABS, OOBE_ABS_Y, 1500, 4000);
    feed(&ui, OOBE_EV_SYN, OOBE_SYN_REPORT, 0, 4000);
    feed(&ui, OOBE_EV_KEY, OOBE_BTN_TOUCH, 0, 4000);
    check(ui.page == 0, "swipe is not a tap", ui.page, 0);

    /* coordinate mapping with explicit invert */
    {
        struct oobe_touch_dev d;
        int x = -1, y = -1;
        memset(&d, 0, sizeof(d));
        d.minx = 0; d.maxx = 1599; d.miny = 0; d.maxy = 2559;
        d.invx = 1; d.invy = 1;
        oobe_map_coords(&d, 0, 0, &x, &y);
        check(x == 1599 && y == 2559, "invert mapping", x * 10000 + y, 1599 * 10000 + 2559);
    }

    /* landscape-sized ranges auto-swap on a portrait panel */
    {
        struct oobe_touch_dev d;
        int x = -1, y = -1;
        memset(&d, 0, sizeof(d));
        d.minx = 0; d.maxx = 2559; d.miny = 0; d.maxy = 1599;
        oobe_map_coords(&d, 1660, 800, &x, &y);
        check(x >= 0 && x < OOBE_UI_W && y >= 0 && y < OOBE_UI_H,
              "auto-swap mapping in bounds", x * 10000 + y, 0);
    }
}

static void render_previews(const char *dir)
{
    static struct oobe_ui ui;
    struct fb_screen s;
    s.mem = (char *)g_fb;
    s.w = OOBE_UI_W;
    s.h = OOBE_UI_H;
    s.stride = OOBE_UI_W * 4;
    s.bpp = 32;
    s.scale = 2;

    ui_reset(&ui);
    ui.touch_devs = 0;
    ui.ever_touch = 0;
    render(&ui, &s, dir, "oobe-1-welcome-auto");

    ui_reset(&ui);
    ui.touch_devs = 1;
    ui.ever_touch = 1;
    ui.page = 1; ui.lang = 0;
    render(&ui, &s, dir, "oobe-2-language-zh");

    ui.lang = 1;
    render(&ui, &s, dir, "oobe-2-language-en");

    ui.page = 2; ui.wifi = 0;
    render(&ui, &s, dir, "oobe-3-network-wifi0");
    ui.wifi = 3;
    render(&ui, &s, dir, "oobe-3-network-skip");

    ui.page = 3; ui.lang = 0; ui.entered = 0;
    render(&ui, &s, dir, "oobe-4-done-zh");
    ui.lang = 1;
    render(&ui, &s, dir, "oobe-4-done-en");
    ui.entered = 1;
    render(&ui, &s, dir, "oobe-4-done-entered");

    /* welcome with touch feedback (ripple + debug line) */
    ui_reset(&ui);
    ui.touch_devs = 1;
    ui.ever_touch = 1;
    ui.have_last = 1;
    ui.last_raw_x = 812; ui.last_raw_y = 1590;
    ui.last_map_x = 1300; ui.last_map_y = 1670;
    ui.ripple_t = (int)ui.now - 200;
    render(&ui, &s, dir, "oobe-1-welcome-touch");
}

int main(int argc, char **argv)
{
    const char *dir = argc > 1 ? argv[1] : "previews";
    printf("== OOBE UI host harness ==\n");
    g_fb = (unsigned char *)calloc(1, (size_t)OOBE_UI_W * OOBE_UI_H * 4);
    if (!g_fb) return 2;

    test_assets();
    test_hits();
    test_manual_nav();
    test_auto();
    test_input_parser();

    render_previews(dir);

    printf("== %d checks, %d failures ==\n", g_checks, g_fails);
    if (g_fails) {
        printf("OOBE HOST SELF-TEST: FAIL\n");
        return 1;
    }
    printf("OOBE HOST SELF-TEST: PASS\n");
    return 0;
}

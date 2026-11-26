#!/bin/bash
# ds27: add a geometry TEST PATTERN (first 15 s) + DIRTYFB before each flip.
set -eu
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/fb_screen.h
python3 - "$F" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) add dirtyfb struct + ioctl constant after PAGE_FLIP define
s = s.replace('#define DRM_IOCTL_MODE_PAGE_FLIP DRM_IOWR(0xB0, struct drm_mode_crtc_page_flip)',
'''#define DRM_IOCTL_MODE_PAGE_FLIP DRM_IOWR(0xB0, struct drm_mode_crtc_page_flip)

struct drm_clip_rect { unsigned short x1, y1, x2, y2; };
struct drm_mode_fb_dirty_cmd {
    unsigned int fb_id;
    unsigned int flags;
    unsigned int color;
    unsigned int num_clips;
    unsigned long long clips_ptr;
};
#define DRM_IOCTL_MODE_DIRTYFB DRM_IOWR(0xB1, struct drm_mode_fb_dirty_cmd)''')

# 2) add test pattern renderer before fb_render_frame
anchor = 'static void fb_render_frame(const struct fb_screen *s, int sec, const char *geo,'
idx = s.index(anchor)
tp = '''/* big geometry test pattern: 4 coloured quadrants + border + labels */
static void fb_test_pattern(const struct fb_screen *s) {
    i64 w = s->w, h = s->h;
    fb_fill(s, 0, 0, w / 2, h / 2, 0x00ff0000);        /* TL red */
    fb_fill(s, w / 2, 0, w, h / 2, 0x0000ff00);        /* TR green */
    fb_fill(s, 0, h / 2, w / 2, h, 0x000000ff);        /* BL blue */
    fb_fill(s, w / 2, h / 2, w, h, 0x00ffff00);        /* BR yellow */
    i64 bw = 10;
    fb_fill(s, 0, 0, w, bw, 0x00ffffff);
    fb_fill(s, 0, h - bw, w, h, 0x00ffffff);
    fb_fill(s, 0, 0, bw, h, 0x00ffffff);
    fb_fill(s, w - bw, 0, w, h, 0x00ffffff);
    /* centre marker */
    fb_fill(s, w / 2 - 60, h / 2 - 60, w / 2 + 60, h / 2 + 60, 0x00ffffff);
    fb_fill(s, w / 2 - 50, h / 2 - 50, w / 2 + 50, h / 2 + 50, 0x00000000);
    {
        int os = s->scale; s->scale = 4;
        i64 lh = 16 * 4 + 6;
        fb_text(s, w / 2 - 8 * 4 * 10, h / 2 - lh, "H7 TEST", 0x00ffffff);
        fb_text(s, w / 2 - 8 * 4 * 12, h / 2 + lh, "1600x2560", 0x00ffffff);
        s->scale = os;
    }
    {
        int os = s->scale; s->scale = 4;
        fb_text(s, 40, 40, "TL", 0x00ffffff);
        fb_text(s, w - 40 - 8 * 4 * 2, 40, "TR", 0x00000000);
        fb_text(s, 40, h - 40 - 16 * 4, "BL", 0x00ffffff);
        fb_text(s, w - 40 - 8 * 4 * 2, h - 40 - 16 * 4, "BR", 0x00000000);
        s->scale = os;
    }
}

'''
s = s[:idx] + tp + s[idx:]

# 3) add dirtyfb helper after fb_drm_flip
anchor2 = '/* ---------------- H7 process summary (services / zombies) ---------------- */'
idx2 = s.index(anchor2)
dirty = '''static void fb_drm_dirty(struct fb_drm_state *st, int idx) {
    struct drm_clip_rect rect;
    rect.x1 = 0; rect.y1 = 0;
    rect.x2 = (unsigned short)(st->mode.hdisplay > 0xffff ? 0xffff : st->mode.hdisplay);
    rect.y2 = (unsigned short)(st->mode.vdisplay > 0xffff ? 0xffff : st->mode.vdisplay);
    struct drm_mode_fb_dirty_cmd d;
    for (i64 k = 0; k < (i64)sizeof(d); k++) ((char *)&d)[k] = 0;
    d.fb_id = st->fb_id[idx];
    d.num_clips = 1;
    d.clips_ptr = (unsigned long long)(i64)&rect;
    i64 r = fb_drm_ioctl(st->fd, DRM_IOCTL_MODE_DIRTYFB, &d);
    if (r != 0) mlog("drm dirty fail", r);
}

'''
s = s[:idx2] + dirty + s[idx2:]

# 4) child loop: show test pattern for first 15 s, dirtyfb before flip
old = '''    for (;;) {
        if (sec == 0 || (sec % 5) == 0) fb_scan_procs(&ps);
        struct fb_screen cur;
        cur.mem = use_drm ? drm.mem[drm.next] : s.mem;
        cur.w = s.w; cur.h = s.h; cur.stride = s.stride; cur.bpp = s.bpp; cur.scale = s.scale;
        fb_render_frame(&cur, sec, geo, &ps);
        if (use_drm) fb_drm_flip(&drm);
        if (sec == 3 || sec == 30 || sec == 90 || sec == 150 || sec == 240)
            fb_dump_ppm(&cur, fb_snap_path);
        sec++;
        sleep_s(1);
    }'''
new = '''    for (;;) {
        if (sec == 0 || (sec % 5) == 0) fb_scan_procs(&ps);
        struct fb_screen cur;
        cur.mem = use_drm ? drm.mem[drm.next] : s.mem;
        cur.w = s.w; cur.h = s.h; cur.stride = s.stride; cur.bpp = s.bpp; cur.scale = s.scale;
        if (sec < 15) {
            fb_test_pattern(&cur);
        } else {
            fb_render_frame(&cur, sec, geo, &ps);
        }
        if (use_drm) {
            fb_drm_dirty(&drm, drm.next);
            fb_drm_flip(&drm);
        }
        if (sec == 5 || sec == 30 || sec == 90 || sec == 150 || sec == 240)
            fb_dump_ppm(&cur, fb_snap_path);
        sec++;
        sleep_s(1);
    }'''
assert old in s
s = s.replace(old, new, 1)
p.write_text(s)
print("test pattern + dirtyfb patched")
PY
grep -n 'fb_test_pattern\|DIRTYFB\|sec < 15' "$F" | head

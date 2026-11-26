#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""G4 self-drawn first frame: compose an H7-authentic boot splash and bake it
into an RLE asset + C include for the preinit DRM framebuffer (fb_screen.h).

Sources of the artwork (all extracted offline from the H7 donor, see
scripts/extract_brand_v2.sh):
  assets/h7-huawei-wordmark.png    HUAWEI wordmark, from cust_bootvideo.mp4 frame 240
  assets/h7-boot-final-card.png    "HarmonyOS ... Powered by OpenHarmony",
                                   from cust_bootvideo.mp4 final frame (479)
  assets/fig_logo_3.png            Huawei flower (settings logo, alpha mask)
  donor fonts: HarmonyOS_Sans.ttf / HarmonyOS_Sans_SC.ttf

Outputs (all under work/graphics-line/software-fallback/):
  assets/splash-h7-1600x2560.png           composed source (what the panel shows)
  assets/splash-h7-rle-preview-1600x2560.png  decoded-from-RLE preview (== C path)
  data/splash_section.h                    palette + per-row RLE + fb_splash_draw/overlay
  data/splash-decode-check.txt             decode verification + fingerprint

Framebuffer facts (from work/boot-image/h7/fb_screen.h):
  * XRGB8888 words (0x00RRGGBB), 1600x2560 at these test builds, scale=2
  * splash asset is native 1600x2560 -> C decoder is a 1:1 copy (scale factor is
    computed from the actual framebuffer, so smaller buffers still work)
  * per-row RLE keeps the ramdisk cost at ~0.2-0.4 MB instead of 16 MB raw
"""
import os
import sys
import math
from PIL import Image, ImageDraw, ImageFont

ROOT = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback"
FONT_DIR = "/var/tmp/w10sys/system/fonts"
W, H = 1600, 2560

BG = (0, 0, 0)
WHITE = (240, 240, 240)
GRAY = (168, 168, 168)
DIM = (108, 108, 108)
BLUE = (58, 158, 255)
DARKBLUE = (16, 48, 96)


def font(path, size):
    try:
        return ImageFont.truetype(path, size)
    except Exception as e:
        print("WARN font %s: %s" % (path, e), file=sys.stderr)
        return ImageFont.load_default()


def paste_rgb(canvas, im, cx, cy):
    """paste an RGB image (black background from the video) at center (cx, cy)."""
    canvas.paste(im, (int(cx - im.width / 2), int(cy - im.height / 2)))


def paste_alpha(canvas, im, cx, cy):
    canvas.paste(im, (int(cx - im.width / 2), int(cy - im.height / 2)), im)


def resize_w(im, width):
    return im.resize((width, max(1, int(im.height * width / im.width))), Image.LANCZOS)


def compose():
    img = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(img)

    # ---- HUAWEI wordmark (upper brand mark, from the real boot animation) ----
    hw = Image.open(os.path.join(ROOT, "assets", "h7-huawei-wordmark.png")).convert("RGB")
    hw = resize_w(hw, 300)
    paste_rgb(img, hw, W // 2, 430)

    # ---- H7 boot final card: HarmonyOS + Powered by OpenHarmony ----
    card = Image.open(os.path.join(ROOT, "assets", "h7-boot-final-card.png")).convert("RGB")
    card = resize_w(card, 880)
    paste_rgb(img, card, W // 2, 1040)

    # ---- device / milestone lines under the brand card ----
    f_dev = font(os.path.join(FONT_DIR, "HarmonyOS_Sans.ttf"), 36)
    t = "HarmonyOS 7  for HUAWEI MatePad 11  (DBY-W09)"
    tw = d.textlength(t, font=f_dev)
    d.text(((W - tw) / 2, 1490), t, font=f_dev, fill=WHITE)

    # thin separator
    d.line([(W // 2 - 260, 1560), (W // 2 + 260, 1560)], fill=DARKBLUE, width=3)

    # Chinese line is baked in, so the earliest screen needs no font service.
    f_cjk = font(os.path.join(FONT_DIR, "HarmonyOS_Sans_SC.ttf"), 44)
    t = "正在启动 HarmonyOS"
    tw = d.textlength(t, font=f_cjk)
    d.text(((W - tw) / 2, 1600), t, font=f_cjk, fill=(205, 205, 205))

    f_small = font(os.path.join(FONT_DIR, "HarmonyOS_Sans.ttf"), 26)
    t = "H7 user space bring-up  |  recovery test image  |  DBY-W09"
    tw = d.textlength(t, font=f_small)
    d.text(((W - tw) / 2, 1686), t, font=f_small, fill=DIM)

    # ---- static frame of the runtime area: progress bar + spinner ring ----
    d.rounded_rectangle([300, 2216, 1300, 2236], radius=10, outline=DARKBLUE, width=3)
    cx, cy, r = W // 2, 2335, 42
    for i in range(12):
        a = math.radians(i * 30)
        x = cx + r * math.sin(a)
        y = cy - r * math.cos(a)
        d.ellipse([x - 5, y - 5, x + 5, y + 5], fill=(64, 64, 64))
    return img


def quantize(img):
    q = img.convert("RGB").quantize(colors=64, method=Image.MEDIANCUT, dither=Image.NONE)
    pal = q.getpalette()[: 64 * 3]
    cols = []
    for i in range(64):
        r, g, b = pal[3 * i], pal[3 * i + 1], pal[3 * i + 2]
        cols.append((r, g, b))
    return q, cols


def rle_rows(q):
    w, h = q.size
    idx = q.tobytes()
    row_off = [0]
    counts = []
    ids = []
    for y in range(h):
        row = idx[y * w:(y + 1) * w]
        x = 0
        while x < w:
            c = row[x]
            n = 1
            while x + n < w and row[x + n] == c and n < 65535:
                n += 1
            counts.append(n)
            ids.append(c)
            x += n
        row_off.append(len(counts))
        assert sum(counts[row_off[-2]:row_off[-1]]) == w, "row %d bad" % y
    return row_off, counts, ids


def fmt_u32(name, vals, per=12):
    out = ["static const unsigned int %s[%d] = {" % (name, len(vals))]
    for i in range(0, len(vals), per):
        out.append("    " + ", ".join("0x%08x" % v for v in vals[i:i + per]) + ",")
    out.append("};")
    return "\n".join(out)


def fmt_u16(name, vals, per=16):
    out = ["static const unsigned short %s[%d] = {" % (name, len(vals))]
    for i in range(0, len(vals), per):
        out.append("    " + ", ".join(str(v) for v in vals[i:i + per]) + ",")
    out.append("};")
    return "\n".join(out)


def fmt_u8(name, vals, per=24):
    out = ["static const unsigned char %s[%d] = {" % (name, len(vals))]
    for i in range(0, len(vals), per):
        out.append("    " + ", ".join(str(v) for v in vals[i:i + per]) + ",")
    out.append("};")
    return "\n".join(out)


HEADER = r'''/* splash_section.h - GENERATED by scripts/make_splash_asset.py (do not edit).
 *
 * Self-drawn H7 first frame for the DBY-W09 recovery initrd (no GPU, no H7
 * libraries, no font service): palette RLE image decoded straight into the
 * preinit DRM framebuffer, plus a runtime progress/spinner overlay.
 *
 * Artwork provenance (extracted offline from the H7 donor boot animation):
 *   HUAWEI wordmark        = cust_bootvideo.mp4 frame 240 (H7 default boot anim)
 *   HarmonyOS/Powered by   = cust_bootvideo.mp4 final frame (479)
 *
 * Include point: work/boot-image/h7/fb_screen.h, after fb_u2s() (needs
 * struct fb_screen, fb_wr32, fb_fill, fb_text, fb_u2s).
 *
 * Call point: fb_render_frame(), after the kmsg collection and before drawing
 * the log page:
 *
 *     if (sec < SPLASH_SECONDS) {
 *         fb_splash_draw(s);
 *         fb_splash_overlay(s, sec, ps->total, ps->alive);
 *         return;
 *     }
 *
 * Recommended: also skip the splash when /no-splash exists in the initrd root
 * (keeps the pure log page available for debugging without a rebuild).
 */
#ifndef B0_SPLASH_SECTION_H
#define B0_SPLASH_SECTION_H

#define SPLASH_W %(w)d
#define SPLASH_H %(h)d
#define SPLASH_SECONDS 10   /* splash page duration; then the live log page takes over */

static const unsigned int splash_palette[%(npal)d] = {
%(palette)s
};

%(row_off)s

%(counts)s

%(ids)s

/* Decode the baked RLE image into the framebuffer (nearest-neighbour scaling
 * if the framebuffer is not exactly SPLASH_W x SPLASH_H). */
static void fb_splash_draw(const struct fb_screen *s) {
    i64 sc_w = s->w / SPLASH_W;
    i64 sc_h = s->h / SPLASH_H;
    if (sc_w < 1) sc_w = 1;
    if (sc_h < 1) sc_h = 1;
    for (i64 sy = 0; sy < SPLASH_H; sy++) {
        unsigned int off = splash_row_off[sy];
        unsigned int end = splash_row_off[sy + 1];
        i64 sx = 0;
        for (unsigned int k = off; k < end; k++) {
            unsigned int color = splash_palette[splash_run_index[k]];
            unsigned int cnt = splash_run_count[k];
            for (unsigned int c = 0; c < cnt; c++, sx++) {
                if (sx >= SPLASH_W) break;
                for (i64 dy = 0; dy < sc_h; dy++) {
                    i64 py = sy * sc_h + dy;
                    if (py >= s->h) break;
                    char *row = s->mem + py * s->stride;
                    for (i64 dx = 0; dx < sc_w; dx++) {
                        i64 px = sx * sc_w + dx;
                        if (px < s->w) fb_wr32(row, px * 4, color);
                    }
                }
            }
        }
    }
}

/* Animated overlay: progress bar + 12-dot spinner + status line.
 * procs/alive come from the existing process scan (fb_ps). */
static void fb_splash_overlay(const struct fb_screen *s, int sec, int procs, int alive) {
    i64 sc = s->h / SPLASH_H;
    if (sc < 1) sc = 1;
    /* progress bar: +3%%/s, full at ~33s (the splash always hands over at SPLASH_SECONDS) */
    i64 bx0 = 300 * sc, bx1 = 1300 * sc, by0 = 2216 * sc, by1 = 2236 * sc;
    fb_fill(s, bx0, by0, bx1, by1, 0x00081424);
    i64 pct = (i64)sec * 3;
    if (pct > 100) pct = 100;
    i64 fill_x = bx0 + (bx1 - bx0) * pct / 100;
    if (fill_x > bx0)
        fb_fill(s, bx0, by0 + 3, fill_x, by1 - 3, 0x003a9eff);
    /* spinner: 12 dots, radius 42*sc around (800*sc, 2335*sc) */
    static const int dotx[12] = {0, 20, 35, 40, 35, 20, 0, -20, -35, -40, -35, -20};
    static const int doty[12] = {-40, -35, -20, 0, 20, 35, 40, 35, 20, 0, -20, -35};
    i64 cx = 800 * sc, cyd = 2335 * sc;
    int act = (sec * 2) %% 12;
    for (int i = 0; i < 12; i++) {
        unsigned int col = (i == act) ? 0x00ffffff : 0x00464646;
        i64 x = cx + dotx[i] * sc, y = cyd + doty[i] * sc;
        fb_fill(s, x - 5 * sc, y - 5 * sc, x + 6 * sc, y + 6 * sc, col);
    }
    /* status line (ASCII, existing font8x16 path; no font service needed) */
    {
        char st[160];
        int n = 0;
        const char *p1 = "t=";
        while (*p1) st[n++] = *p1++;
        n += fb_u2s(st + n, sec);
        const char *p2 = "s  procs=";
        while (*p2) st[n++] = *p2++;
        n += fb_u2s(st + n, procs);
        const char *p3 = "  alive=";
        while (*p3) st[n++] = *p3++;
        n += fb_u2s(st + n, alive);
        const char *p4 = "  starting H7 user space...";
        while (*p4) st[n++] = *p4++;
        st[n] = 0;
        fb_text(s, 16 * sc, 2452 * sc, st, 0x00a0e0ff);
    }
}

#endif /* B0_SPLASH_SECTION_H */
'''


def main():
    os.makedirs(os.path.join(ROOT, "assets"), exist_ok=True)
    os.makedirs(os.path.join(ROOT, "data"), exist_ok=True)
    img = compose()
    img.save(os.path.join(ROOT, "assets", "splash-h7-1600x2560.png"))

    q, cols = quantize(img)
    row_off, counts, ids = rle_rows(q)
    data_bytes = 4 * len(row_off) + 2 * len(counts) + len(ids)
    print("palette: %d colors" % len(cols))
    print("runs=%d data=%d B (%.1f KiB) rows=%d" % (
        len(counts), data_bytes, data_bytes / 1024.0, H))

    pal_entries = ["    0x%08x,  /* #%02x%02x%02x */" % (
        (c[0] << 16) | (c[1] << 8) | c[2], c[0], c[1], c[2]) for c in cols]
    hdr = HEADER % dict(
        w=W, h=H, npal=len(cols),
        palette="\n".join(pal_entries),
        row_off=fmt_u32("splash_row_off", row_off),
        counts=fmt_u16("splash_run_count", counts),
        ids=fmt_u8("splash_run_index", ids),
    )
    with open(os.path.join(ROOT, "data", "splash_section.h"), "w", encoding="utf-8") as fh:
        fh.write(hdr)

    # ---- verify RLE round-trip exactly (host-side, mirrors the C decoder) ----
    dec = bytearray(W * H)
    for y in range(H):
        sx = 0
        for k in range(row_off[y], row_off[y + 1]):
            c = ids[k]
            for _ in range(counts[k]):
                dec[y * W + sx] = c
                sx += 1
            if sx > W:
                raise SystemExit("row %d overflow" % y)
        if sx != W:
            raise SystemExit("row %d underflow (%d)" % (y, sx))
    if bytes(dec) != q.tobytes():
        raise SystemExit("RLE decode mismatch vs quantized source")

    # preview exactly as the C decoder will paint it (800x1280 -> 1600x2560 here 1:1)
    prev = Image.new("RGB", (W, H))
    pp = prev.load()
    for y in range(H):
        for x in range(W):
            pp[x, y] = cols[dec[y * W + x]]
    prev.save(os.path.join(ROOT, "assets", "splash-h7-rle-preview-1600x2560.png"))

    def fnv1a(b, h=0x811c9dc5):
        for x in b:
            h ^= x
            h = (h * 0x01000193) & 0xFFFFFFFF
        return h
    fp = fnv1a(bytes(dec))
    hist = {}
    for i in dec:
        hist[i] = hist.get(i, 0) + 1
    with open(os.path.join(ROOT, "data", "splash-decode-check.txt"), "w") as fh:
        fh.write("source: assets/splash-h7-1600x2560.png (Pillow quantize %d colors, MEDIANCUT, no dither)\n" % len(cols))
        fh.write("asset: %dx%d native panel resolution; C decoder handles scaling for other sizes\n" % (W, H))
        fh.write("RLE: per-row (count u16, palette index u8); rows=%d runs=%d data=%d B (%.1f KiB)\n" %
                 (H, len(counts), data_bytes, data_bytes / 1024.0))
        fh.write("decode(host python) == quantized source : EXACT MATCH\n")
        fh.write("decoded index-buffer fnv1a32 = 0x%08x\n" % fp)
        fh.write("palette usage:\n")
        for i in range(len(cols)):
            fh.write("  idx %2d #%02x%02x%02x : %d px\n" %
                     (i, cols[i][0], cols[i][1], cols[i][2], hist.get(i, 0)))
    print("wrote data/splash_section.h")
    print("fnv1a32(decoded indices) = 0x%08x" % fp)


if __name__ == "__main__":
    main()

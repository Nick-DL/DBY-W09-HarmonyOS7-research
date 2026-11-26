#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""OOBE UI asset generator (task-23 / O2).

Composes the four H7-style OOBE pages + interactive element sprites, encodes them
as palette+alpha RLE, and emits the C header that the preinit renderer includes.

Design:
  * 1600x2560 panel space (DBY native mode), draw calls scale to the real fb.
  * One shared background image (H7 OOBE orb art from HwStartupGuide ball_bg_port.mp4,
    darkened/blue-tinted for the requested H7 dark style), 800x1280 -> upscaled 2x.
  * Every page element is a small alpha sprite (RGBA 4-bit alpha, 32-color palette)
    blitted on top: titles, subtitles, language cards (normal/selected), Wi-Fi rows
    (normal/selected), buttons, hints, toast, back arrow, top bar.
  * Element view lists are generated here so the C renderer is data-driven and the
    Python/C layouts cannot drift.

Outputs (all under work/oobe-ui/renderer/):
  oobe_ui_assets.h        images + data + view tables + hit rects (generated)
  assets/*.png            per-sprite PNGs for review (generated)
  data/asset-stats.txt    size/palette/rle stats

Fonts used (from the H7 donor): HarmonyOS_Sans_SC.ttf (CJK+Latin), HYQiHeiL3.ttf (titles).
"""
import os
import sys
import math

from PIL import Image, ImageDraw, ImageFont, ImageEnhance, ImageFilter

ROOT = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui/renderer"
FONT_DIR = "/var/tmp/w10sys/system/fonts"
EXTRACT = os.path.join(ROOT, "assets", "extracted")
BRAND = os.path.join(ROOT, "assets", "brand")
OUT_H = os.path.join(ROOT, "oobe_ui_assets.h")
STATS = os.path.join(ROOT, "assets", "asset-stats.txt")

W, H = 1600, 2560
OOBE_ENCODE_W, OOBE_ENCODE_H = 1600, 2560

# ---- palette / style (H7 dark + blue accent) ----
C_BG = (10, 16, 26, 255)
C_WHITE = (245, 248, 252, 255)
C_TEXT = (226, 233, 242, 255)
C_GRAY = (158, 172, 188, 255)
C_DIM = (104, 118, 136, 255)
C_ACCENT = (10, 89, 247, 255)      # H7 primary #0A59F7
C_ACCENT_DEEP = (8, 56, 160, 255)
C_CARD = (20, 29, 41, 255)
C_CARD_SEL = (15, 43, 77, 255)
C_CARD_BORDER = (44, 60, 78, 255)
C_OK = (64, 199, 132, 255)

FONT_CJK = os.path.join(FONT_DIR, "HarmonyOS_Sans_SC.ttf")
FONT_TITLE = os.path.join(FONT_DIR, "HYQiHeiL3.ttf")
FONT_LATIN = os.path.join(FONT_DIR, "HarmonyOS_Sans.ttf")


def _font(path, size):
    try:
        return ImageFont.truetype(path, size)
    except Exception as e:
        print("WARN font %s: %s" % (path, e), file=sys.stderr)
        return ImageFont.load_default()


def cjk(size):
    return _font(FONT_CJK, size)


def title_font(size):
    # HYQiHeiL3 has broken textbbox metrics under Pillow (height=0), so use the
    # HarmonyOS Sans SC face for titles too (same family look as H7).
    return _font(FONT_CJK, size)


def latin(size):
    return _font(FONT_LATIN, size)


# ---------------------------------------------------------------- primitives

def new_canvas(w, h):
    return Image.new("RGBA", (w, h), (0, 0, 0, 0))


def text_size(draw, text, font):
    b = draw.textbbox((0, 0), text, font=font)
    return b[2] - b[0], b[3] - b[1], b


def text_sprite(text, font, fill, pad=6, line_gap=0):
    """single-line text sprite with a small transparent pad."""
    tmp = Image.new("RGBA", (8, 8))
    d = ImageDraw.Draw(tmp)
    w, h, b = text_size(d, text, font)
    img = new_canvas(w + pad * 2, h + pad * 2)
    d = ImageDraw.Draw(img)
    d.text((pad - b[0], pad - b[1]), text, font=font, fill=fill)
    return img


def center_text(img, y, text, font, fill):
    d = ImageDraw.Draw(img)
    w, h, b = text_size(d, text, font)
    d.text(((img.width - w) // 2 - b[0], y - b[1]), text, font=font, fill=fill)


def round_rect(draw, box, r, fill=None, outline=None, width=1):
    draw.rounded_rectangle(box, radius=r, fill=fill, outline=outline, width=width)


def button(label, w=800, h=112, kind="primary", font_size=44):
    img = new_canvas(w, h)
    d = ImageDraw.Draw(img)
    if kind == "primary":
        d.rounded_rectangle([0, 0, w - 1, h - 1], radius=h // 2, fill=C_ACCENT)
        fg = (255, 255, 255, 255)
    elif kind == "outline":
        d.rounded_rectangle([0, 0, w - 1, h - 1], radius=h // 2, fill=None,
                            outline=C_ACCENT_DEEP, width=3)
        fg = C_ACCENT
    else:  # ghost
        d.rounded_rectangle([0, 0, w - 1, h - 1], radius=h // 2, fill=(30, 42, 58, 255))
        fg = C_TEXT
    f = cjk(font_size)
    tw, th, b = text_size(d, label, f)
    d.text(((w - tw) // 2 - b[0], (h - th) // 2 - b[1]), label, font=f, fill=fg)
    return img


def check_badge(size=52, color=C_ACCENT):
    img = new_canvas(size, size)
    d = ImageDraw.Draw(img)
    d.ellipse([0, 0, size - 1, size - 1], fill=color)
    lw = max(4, size // 10)
    pts = [(size * 0.26, size * 0.54), (size * 0.44, size * 0.72),
           (size * 0.76, size * 0.32)]
    d.line(pts, fill=(255, 255, 255, 255), width=lw, joint="curve")
    return img


def radio_icon(selected, size=44):
    img = new_canvas(size, size)
    d = ImageDraw.Draw(img)
    if selected:
        d.ellipse([0, 0, size - 1, size - 1], fill=C_ACCENT)
        d.ellipse([size // 2 - 8, size // 2 - 8, size // 2 + 8, size // 2 + 8],
                  fill=(255, 255, 255, 255))
    else:
        d.ellipse([1, 1, size - 2, size - 2], outline=C_CARD_BORDER, width=3)
    return img


def lang_card(name, sub, zh, w=1120, h=180, selected=False):
    img = new_canvas(w, h)
    d = ImageDraw.Draw(img)
    fill = C_CARD_SEL if selected else C_CARD
    outline = C_ACCENT if selected else C_CARD_BORDER
    d.rounded_rectangle([0, 0, w - 1, h - 1], radius=26, fill=fill,
                        outline=outline, width=4 if selected else 2)
    # left glyph badge: 文 / A
    bx, by, bs = 42, (h - 96) // 2, 96
    d.rounded_rectangle([bx, by, bx + bs, by + bs], radius=22,
                        fill=(24, 52, 88, 255) if zh else (34, 40, 52, 255))
    f = cjk(54) if zh else latin(56)
    tw, th, b = text_size(d, name[0], f)
    d.text((bx + (bs - tw) // 2 - b[0], by + (bs - th) // 2 - b[1]), name[0],
           font=f, fill=C_ACCENT if zh else C_TEXT)
    # labels
    f1 = cjk(56)
    f2 = latin(28)
    d.text((bx + bs + 34, 30), name, font=f1, fill=C_WHITE)
    d.text((bx + bs + 34, 104), sub, font=f2, fill=C_GRAY)
    # right state
    if selected:
        cb = check_badge(52)
        img.alpha_composite(cb, (w - 52 - 42, (h - 52) // 2))
    else:
        ri = radio_icon(False)
        img.alpha_composite(ri, (w - 44 - 42, (h - 44) // 2))
    return img


def wifi_icon(size=56, color=C_ACCENT):
    img = new_canvas(size, size)
    d = ImageDraw.Draw(img)
    cx, base = size // 2, size - 8
    for i, r in enumerate((0.40, 0.66, 0.92)):
        rr = int(size * r)
        d.arc([cx - rr, base - rr, cx + rr, base + rr], start=225, end=315,
              fill=color, width=max(3, size // 14))
    d.ellipse([cx - 4, base - 8, cx + 5, base + 1], fill=color)
    return img


def signal_bars(level, w=64, h=44, color=C_ACCENT):
    img = new_canvas(w, h)
    d = ImageDraw.Draw(img)
    n = 4
    bw = 10
    gap = (w - n * bw) // (n - 1)
    for i in range(n):
        bh = int(h * (0.32 + 0.68 * (i + 1) / n))
        x = i * (bw + gap)
        col = color if i < level else (70, 82, 98, 255)
        d.rounded_rectangle([x, h - bh, x + bw, h], radius=3, fill=col)
    return img


def wifi_row(ssid, sub, bars, w=1240, h=160, selected=False, skip=False):
    img = new_canvas(w, h)
    d = ImageDraw.Draw(img)
    fill = C_CARD_SEL if selected else C_CARD
    outline = C_ACCENT if selected else C_CARD_BORDER
    d.rounded_rectangle([0, 0, w - 1, h - 1], radius=24, fill=fill,
                        outline=outline, width=4 if selected else 2)
    if skip:
        f = cjk(42)
        tw, th, b = text_size(d, ssid, f)
        d.text(((w - tw) // 2 - b[0], (h - th) // 2 - b[1]), ssid, font=f, fill=C_GRAY)
        if selected:
            img.alpha_composite(check_badge(46), (w - 46 - 34, (h - 46) // 2))
        return img
    icon = wifi_icon(64, C_ACCENT if selected else C_GRAY)
    img.alpha_composite(icon, (40, (h - 64) // 2))
    d.text((134, 34), ssid, font=cjk(44), fill=C_WHITE)
    d.text((134, 96), sub, font=latin(26), fill=C_GRAY)
    bars_img = signal_bars(bars)
    img.alpha_composite(bars_img, (w - 64 - 116, (h - 44) // 2))
    if selected:
        img.alpha_composite(check_badge(48), (w - 48 - 44, (h - 48) // 2))
    return img


def header_sprite(title, subtitle, tw_size=92, sub_size=32):
    """title (white) + subtitle (gray) as one transparent sprite."""
    f1, f2 = title_font(tw_size), cjk(sub_size)
    tmp = Image.new("RGBA", (8, 8))
    d = ImageDraw.Draw(tmp)
    w1, h1, b1 = text_size(d, title, f1)
    w2, h2, b2 = text_size(d, subtitle, f2)
    w = max(w1, w2) + 40
    h = 20 + h1 + 26 + h2 + 20
    img = new_canvas(w, h)
    d = ImageDraw.Draw(img)
    d.text(((w - w1) // 2 - b1[0], 20 - b1[1]), title, font=f1, fill=C_WHITE)
    d.text(((w - w2) // 2 - b2[0], 20 + h1 + 26 - b2[1]), subtitle, font=f2, fill=C_GRAY)
    return img


def _white_from_luma(im):
    """turn a black-background white-art PNG into a transparent white RGBA image."""
    rgb = im.convert("RGB")
    g = rgb.convert("L")
    out = Image.new("RGBA", rgb.size, (0, 0, 0, 0))
    wp = Image.new("RGB", rgb.size, C_WHITE[:3])
    out.paste(wp, (0, 0), g)
    return out


def brand_sprite():
    """HUAWEI wordmark + HarmonyOS card, as in the approved splash."""
    hw = _white_from_luma(Image.open(os.path.join(BRAND, "huawei-wordmark.png")))
    card = _white_from_luma(Image.open(os.path.join(BRAND, "harmonyos-card.png")))
    cw = 720
    card = card.resize((cw, int(card.height * cw / card.width)), Image.LANCZOS)
    hw_w = 260
    hw = hw.resize((hw_w, int(hw.height * hw_w / hw.width)), Image.LANCZOS)
    w = max(card.width, hw.width) + 20
    h = hw.height + 30 + card.height + 10
    img = new_canvas(w, h)
    img.alpha_composite(hw, ((w - hw.width) // 2, 0))
    img.alpha_composite(card, ((w - card.width) // 2, hw.height + 30))
    return img


def _tint_alpha(img, rgb):
    a = img.split()[-1]
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    px = Image.new("RGB", img.size, rgb)
    out.paste(px, (0, 0), a)
    out.putalpha(a)
    return out


# ---------------------------------------------------------------- background

def make_background():
    src = Image.open(os.path.join(EXTRACT, "ball_frame_03.png")).convert("RGB")
    # cover-fit to 800x1280
    tw, th = 800, 1280
    s = max(tw / src.width, th / src.height)
    im = src.resize((int(src.width * s + 1), int(src.height * s + 1)), Image.LANCZOS)
    left = (im.width - tw) // 2
    top = (im.height - th) // 2
    im = im.crop((left, top, left + tw, top + th))
    # dark + blue transform: keep orb structure as deep-blue light fields
    g = im.convert("L").filter(ImageFilter.GaussianBlur(2))
    out = Image.new("RGB", (tw, th))
    op, gp = out.load(), g.load()
    for y in range(th):
        # vertical gradient mask (top darker than bottom)
        vy = 0.55 + 0.45 * (y / float(th - 1))
        for x in range(tw):
            v = gp[x, y] / 255.0
            r = int(4 + 24 * v * vy)
            gg = int(8 + 40 * v * vy)
            b = int(16 + 78 * v * vy)
            op[x, y] = (min(255, r), min(255, gg), min(255, b))
    # vignette
    px = out.load()
    cx, cy = tw / 2.0, th / 2.0
    for y in range(th):
        for x in range(tw):
            dx, dy = (x - cx) / cx, (y - cy) / cy
            d = math.sqrt(dx * dx + dy * dy)
            k = max(0.45, 1.0 - 0.38 * d * d)
            r, gg, b = px[x, y]
            px[x, y] = (int(r * k), int(gg * k), int(b * k))
    # subtle top bar gradient band
    d = ImageDraw.Draw(out)
    for i in range(70):
        a = int(40 * (1 - i / 70.0))
        d.line([(0, i), (tw, i)], fill=(6, 10, 18))
    return out


# ---------------------------------------------------------------- RLE encode

def encode_image(img, max_colors=48, opaque=False):
    """RGBA image -> (palette RGB list, row_off, counts, indices, alphas)."""
    w, h = img.size
    rgba = img.convert("RGBA")
    # quantize RGB only on visible pixels; transparent pixels -> black (a=0 anyway)
    rgb = Image.new("RGB", (w, h), (0, 0, 0))
    rp, sp = rgb.load(), rgba.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = sp[x, y]
            if a >= 8:
                rp[x, y] = (r, g, b)
    q = rgb.quantize(colors=max_colors, method=Image.MEDIANCUT, dither=Image.NONE)
    pal = q.getpalette()
    cols = []
    for i in range(max_colors):
        cols.append((pal[3 * i] if 3 * i < len(pal) else 0,
                     pal[3 * i + 1] if 3 * i + 1 < len(pal) else 0,
                     pal[3 * i + 2] if 3 * i + 2 < len(pal) else 0))
    idx = q.tobytes()
    row_off = [0]
    cnt, ids, als = [], [], []
    for y in range(h):
        x = 0
        while x < w:
            i0 = idx[y * w + x]
            a0 = 15 if opaque else sp[x, y][3] * 15 // 255
            n = 1
            while x + n < w:
                i1 = idx[y * w + x + n]
                a1 = 15 if opaque else sp[x + n, y][3] * 15 // 255
                if i1 != i0 or a1 != a0 or n >= 65535:
                    break
                n += 1
            cnt.append(n)
            ids.append(i0)
            als.append(a0)
            x += n
        row_off.append(len(cnt))
        assert sum(cnt[row_off[-2]:row_off[-1]]) == w, "row %d bad" % y
    return cols, row_off, cnt, ids, als, q


def img_struct(name, cols, row_off, cnt, ids, als, w, h):
    lines = []
    pal_name = "%s_pal" % name
    ro_name = "%s_row" % name
    cn_name = "%s_cnt" % name
    id_name = "%s_idx" % name
    al_name = "%s_alpha" % name
    lines.append("static const unsigned int %s[%d] = {" % (pal_name, len(cols)))
    for i in range(0, len(cols), 8):
        lines.append("    " + ", ".join("0x%06x" % ((c[0] << 16) | (c[1] << 8) | c[2])
                                        for c in cols[i:i + 8]) + ",")
    lines.append("};")
    lines.append("static const unsigned int %s[%d] = {" % (ro_name, len(row_off)))
    for i in range(0, len(row_off), 12):
        lines.append("    " + ", ".join(str(v) for v in row_off[i:i + 12]) + ",")
    lines.append("};")
    lines.append("static const unsigned short %s[%d] = {" % (cn_name, len(cnt)))
    for i in range(0, len(cnt), 16):
        lines.append("    " + ", ".join(str(v) for v in cnt[i:i + 16]) + ",")
    lines.append("};")
    lines.append("static const unsigned char %s[%d] = {" % (id_name, len(ids)))
    for i in range(0, len(ids), 24):
        lines.append("    " + ", ".join(str(v) for v in ids[i:i + 24]) + ",")
    lines.append("};")
    lines.append("static const unsigned char %s[%d] = {" % (al_name, len(als)))
    for i in range(0, len(als), 24):
        lines.append("    " + ", ".join(str(v) for v in als[i:i + 24]) + ",")
    lines.append("};")
    lines.append("static const oobe_img_t %s = { %d, %d, %d, %s, %s, %s, %s, %s };"
                 % (name, w, h, len(cols), pal_name, ro_name, cn_name, id_name, al_name))
    return "\n".join(lines), len(cnt)


# ---------------------------------------------------------------- layout spec

LAYOUT = {
    "topbar": (0, 70),
    "dots_y": 2292,
    "hint_y": 2360,
    "powered_y": 2500,
    "debug_y": 2442,
    "hits": [
        # id, page, x, y, w, h
        ("START", 0, 400, 1600, 800, 112),
        ("LANG_ZH", 1, 240, 700, 1120, 180),
        ("LANG_EN", 1, 240, 920, 1120, 180),
        ("NEXT_LANG", 1, 400, 1900, 800, 112),
        ("BACK_L", 1, 52, 258, 150, 110),
        ("WIFI_0", 2, 180, 700, 1240, 160),
        ("WIFI_1", 2, 180, 900, 1240, 160),
        ("WIFI_2", 2, 180, 1100, 1240, 160),
        ("WIFI_SKIP", 2, 180, 1320, 1240, 130),
        ("NEXT_NET", 2, 400, 1900, 800, 112),
        ("BACK_N", 2, 52, 258, 150, 110),
        ("ENTER", 3, 400, 1500, 800, 112),
    ],
}


def place(img, sprite, x, y):
    img.alpha_composite(sprite, (int(x), int(y)))


def build_sprites():
    sprites = {}

    def add(name, im, save=True):
        sprites[name] = im
        if save:
            im.save(os.path.join(ROOT, "assets", "sprite_%s.png" % name))

    # top bar
    top = new_canvas(W, 90)
    d = ImageDraw.Draw(top)
    d.text((80, 22), "HARMONYOS 7", font=cjk(30), fill=C_GRAY)
    t = "DBY-W09 · RECOVERY"
    tw, th, b = text_size(d, t, cjk(26))
    d.text((W - 80 - tw - b[0], 26), t, font=cjk(26), fill=C_DIM)
    add("topbar", top)

    # welcome page
    add("brand", brand_sprite())
    add("title_welcome", text_sprite("欢迎使用", title_font(108), C_WHITE, pad=10))
    add("sub_welcome", text_sprite("HarmonyOS 7 · 首次开机设置", cjk(46), C_ACCENT, pad=8))
    add("device_line", text_sprite("HUAWEI MatePad 11  (DBY-W09)", cjk(30), C_GRAY, pad=6))
    add("btn_start", button("开始设置"))

    # language page
    add("hdr_lang", header_sprite("选择语言", "Select your language · 可随时在设置中更改"))
    add("card_zh_n", lang_card("简体中文", "Chinese (Simplified)", True, selected=False))
    add("card_zh_s", lang_card("简体中文", "Chinese (Simplified)", True, selected=True))
    add("card_en_n", lang_card("English", "English (United States)", False, selected=False))
    add("card_en_s", lang_card("English", "English (United States)", False, selected=True))
    add("btn_next", button("下一步"))
    add("note_lang", text_sprite("语言将用于系统界面与输入法，可稍后更改", cjk(28), C_DIM, pad=6))

    # network page
    add("hdr_net", header_sprite("网络连接", "选择 Wi-Fi 网络（演示列表）"))
    add("row0_n", wifi_row("DBY-W09-5G", "WPA2 · 5 GHz", 4, selected=False))
    add("row0_s", wifi_row("DBY-W09-5G", "WPA2 · 5 GHz", 4, selected=True))
    add("row1_n", wifi_row("HarmonyOS-Test", "WPA2 · 2.4 GHz", 3, selected=False))
    add("row1_s", wifi_row("HarmonyOS-Test", "WPA2 · 2.4 GHz", 3, selected=True))
    add("row2_n", wifi_row("Guest-WiFi", "开放网络", 2, selected=False))
    add("row2_s", wifi_row("Guest-WiFi", "开放网络", 2, selected=True))
    add("skip_n", wifi_row("跳过，稍后连接", "", 0, selected=False, skip=True))
    add("skip_s", wifi_row("跳过，稍后连接", "", 0, selected=True, skip=True))
    add("note_net", text_sprite("真实 Wi-Fi 扫描需 H7 连接服务，本页为模拟数据", cjk(28),
                                C_DIM, pad=6))

    # done page
    add("hdr_done", header_sprite("设置完成", "欢迎使用 HarmonyOS 7"))
    add("sum_zh", text_sprite("语言：简体中文", cjk(40), C_WHITE, pad=8))
    add("sum_en", text_sprite("Language: English", latin(38), C_WHITE, pad=8))
    add("note_done", text_sprite("基础设置已保存 · 网络可在系统设置中随时修改", cjk(28),
                                 C_DIM, pad=6))
    add("btn_enter", button("进入桌面"))
    add("note_done2", text_sprite("点击进入桌面（H7 图形栈就绪后显示真实桌面）", cjk(26),
                                  C_DIM, pad=6))
    add("toast", _toast_sprite())

    # hints / bottom
    add("hint_auto", text_sprite("自动演示中 · 未检测到触摸（点按屏幕可交互）",
                                 cjk(28), C_GRAY, pad=8))
    add("hint_touch", text_sprite("触摸屏幕即可交互", cjk(28), C_GRAY, pad=8))
    add("powered", text_sprite("Powered by OpenHarmony", latin(24), C_DIM, pad=6))
    add("back", _back_sprite())
    return sprites


def _toast_sprite():
    w, h = 1040, 150
    img = new_canvas(w, h)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([0, 0, w - 1, h - 1], radius=28, fill=(16, 24, 36, 245),
                        outline=C_ACCENT_DEEP, width=2)
    t = "已进入桌面（演示版）"
    f, fs = cjk(38), cjk(24)
    tw, th, b = text_size(d, t, f)
    d.text(((w - tw) // 2 - b[0], 34 - b[1]), t, font=f, fill=C_WHITE)
    s = "真实桌面需 H7 render_service / 图形栈就绪"
    sw, sh, sb = text_size(d, s, fs)
    d.text(((w - sw) // 2 - sb[0], 96 - sb[1]), s, font=fs, fill=C_GRAY)
    return img


def _back_sprite():
    w, h = 150, 110
    img = new_canvas(w, h)
    d = ImageDraw.Draw(img)
    d.line([(44, 30), (18, 55), (44, 80)], fill=C_WHITE, width=6, joint="curve")
    d.line([(18, 55), (66, 55)], fill=C_WHITE, width=6)
    d.text((20, 82), "返回", font=cjk(24), fill=C_GRAY)
    return img


def build_views(sprites):
    """view lists: absolute (x, y) top-left positions for each sprite."""
    views = {}

    def center_x(name):
        return (W - sprites[name].width) // 2

    views["welcome"] = [
        ("brand", center_x("brand"), 250),
        ("title_welcome", center_x("title_welcome"), 1090),
        ("sub_welcome", center_x("sub_welcome"), 1245),
        ("device_line", center_x("device_line"), 1340),
        ("btn_start", center_x("btn_start"), 1590),
    ]

    def lang_view(sel):
        return [
            ("hdr_lang", center_x("hdr_lang"), 380),
            ("card_zh_n" if sel != 0 else "card_zh_s", 240, 700),
            ("card_en_n" if sel != 1 else "card_en_s", 240, 920),
            ("note_lang", center_x("note_lang"), 1240),
            ("btn_next", center_x("btn_next"), 1900),
            ("back", 52, 258),
        ]

    views["lang_zh"] = lang_view(0)
    views["lang_en"] = lang_view(1)

    def net_view(sel):
        rows = []
        for i in range(3):
            rows.append(("row%d_%s" % (i, "s" if sel == i else "n"), 180, 700 + 200 * i))
        rows.append(("skip_s" if sel == 3 else "skip_n", 180, 1320))
        return [
            ("hdr_net", center_x("hdr_net"), 380),
            *rows,
            ("note_net", center_x("note_net"), 1500),
            ("btn_next", center_x("btn_next"), 1900),
            ("back", 52, 258),
        ]

    for i in range(4):
        views["net_%d" % i] = net_view(i)

    def done_view(lang):
        return [
            ("hdr_done", center_x("hdr_done"), 400),
            ("sum_zh" if lang == 0 else "sum_en", center_x("sum_zh" if lang == 0 else "sum_en"), 800),
            ("note_done", center_x("note_done"), 960),
            ("btn_enter", center_x("btn_enter"), 1500),
            ("note_done2", center_x("note_done2"), 1700),
        ]

    views["done_zh"] = done_view(0)
    views["done_en"] = done_view(1)
    return views


# ---------------------------------------------------------------- emit header

HEADER_TOP = r'''/* oobe_ui_assets.h - GENERATED by tools/gen_oobe_assets.py (do not edit).
 *
 * OOBE (first-boot setup) UI assets for the DBY-W09 recovery preinit renderer:
 *   - one shared 800x1280 dark/H7-blue background image (from HwStartupGuide
 *     ball_bg_port.mp4 orb art, darkened + blue tinted)
 *   - per-element alpha sprites (palette RGB + 4-bit alpha, per-row RLE)
 *   - per-page/state element view tables + hit rectangles
 *
 * Used by oobe_ui.h (included in work/boot-image/h7/fb_screen.h, after
 * splash_section.h). All coordinates are in 1600x2560 UI space; the renderer
 * scales to the real framebuffer dimensions.
 */
#ifndef B0_OOBE_UI_ASSETS_H
#define B0_OOBE_UI_ASSETS_H

#define OOBE_UI_W 1600
#define OOBE_UI_H 2560
#define OOBE_SCREEN_W 1600
#define OOBE_SCREEN_H 2560

/* splash shown before the OOBE pages take over (seconds) */
#define OOBE_SPLASH_SECS 3
/* auto-demo timings (ms) when no touch input is available */
#define OOBE_AUTO_WELCOME_MS  4000
#define OOBE_AUTO_LANG_STEP_MS 2000
#define OOBE_AUTO_NET_STEP_MS 1200
#define OOBE_AUTO_DONE_MS     5000
/* idle time after the last successful tap until the demo continues (ms) */
#define OOBE_IDLE_RESUME_MS   15000

typedef struct {
    unsigned short w, h;
    unsigned char ncolors;
    const unsigned int *pal;      /* 0x00RRGGBB */
    const unsigned int *row_off;  /* h+1 entries */
    const unsigned short *cnt;    /* run length */
    const unsigned char *idx;     /* palette index */
    const unsigned char *alpha;   /* 0..15 (15 = opaque) */
} oobe_img_t;

typedef struct {
    const oobe_img_t *img;
    short x, y;                   /* top-left in 1600x2560 UI space */
} oobe_elem_t;

enum {
    OOBE_HIT_NONE = 0,
    OOBE_HIT_START,
    OOBE_HIT_LANG_ZH,
    OOBE_HIT_LANG_EN,
    OOBE_HIT_NEXT_LANG,
    OOBE_HIT_BACK_L,
    OOBE_HIT_WIFI_0,
    OOBE_HIT_WIFI_1,
    OOBE_HIT_WIFI_2,
    OOBE_HIT_WIFI_SKIP,
    OOBE_HIT_NEXT_NET,
    OOBE_HIT_BACK_N,
    OOBE_HIT_ENTER,
};

typedef struct {
    short x, y, w, h;
    unsigned char id;
    unsigned char page;
} oobe_hit_t;

'''



# ---------------------------------------------------------------- draft previews

def _draw_dots(img, active):
    d = ImageDraw.Draw(img)
    n = 4
    sp = 60
    x0 = W // 2 - (n - 1) * sp // 2
    for i in range(n):
        cx = x0 + i * sp
        if i == active:
            d.ellipse([cx - 16, LAYOUT["dots_y"] - 16, cx + 16, LAYOUT["dots_y"] + 16],
                      fill=C_ACCENT)
        elif i < active:
            d.ellipse([cx - 11, LAYOUT["dots_y"] - 11, cx + 11, LAYOUT["dots_y"] + 11],
                      fill=(120, 150, 180, 255))
        else:
            d.ellipse([cx - 11, LAYOUT["dots_y"] - 11, cx + 11, LAYOUT["dots_y"] + 11],
                      outline=(80, 96, 116, 255), width=3)


def render_preview(bg, sprites, views, name, view_key, hint="auto", toast=False):
    img = bg.resize((W, H), Image.LANCZOS).convert("RGBA")
    for nm, x, y in views[view_key]:
        img.alpha_composite(sprites[nm], (int(x), int(y)))
    img.alpha_composite(sprites["topbar"], (0, 90))
    img.alpha_composite(sprites["hint_auto" if hint == "auto" else "hint_touch"],
                        ((W - sprites["hint_auto" if hint == "auto" else "hint_touch"].width) // 2,
                         LAYOUT["hint_y"]))
    img.alpha_composite(sprites["powered"], ((W - sprites["powered"].width) // 2,
                                             LAYOUT["powered_y"]))
    page_idx = {"welcome": 0, "lang_zh": 1, "lang_en": 1, "net_0": 2, "net_1": 2,
                "net_2": 2, "net_3": 2, "done_zh": 3, "done_en": 3}[view_key]
    _draw_dots(img, page_idx)
    if toast:
        img.alpha_composite(sprites["toast"], ((W - sprites["toast"].width) // 2,
                                               LAYOUT.get("toast_y", 1890)))
    os.makedirs(os.path.join(ROOT, "previews"), exist_ok=True)
    img.convert("RGB").save(os.path.join(ROOT, "previews", "draft-%s.png" % name))


def emit_previews(bg, sprites, views):
    render_preview(bg, sprites, views, "1-welcome", "welcome", hint="auto")
    render_preview(bg, sprites, views, "2-language-zh", "lang_zh", hint="auto")
    render_preview(bg, sprites, views, "2-language-en", "lang_en", hint="touch")
    render_preview(bg, sprites, views, "3-network-wifi0", "net_0", hint="auto")
    render_preview(bg, sprites, views, "3-network-skip", "net_3", hint="auto")
    render_preview(bg, sprites, views, "4-done-zh", "done_zh", hint="touch")
    render_preview(bg, sprites, views, "4-done-entered", "done_zh", hint="touch", toast=True)
    render_preview(bg, sprites, views, "4-done-en", "done_en", hint="auto")


def emit():
    sprites = build_sprites()
    bg_small = make_background()
    bg_small.save(os.path.join(ROOT, "assets", "oobe_bg_800x1280.png"))
    # encode the background at full UI resolution so oobe_blit() can treat every
    # asset uniformly in 1600x2560 UI space (nearest upscale done here, not at runtime)
    bg = bg_small.resize((OOBE_ENCODE_W, OOBE_ENCODE_H), Image.LANCZOS)

    stats = ["asset,type,w,h,palette,runs,rle_bytes"]

    parts = [HEADER_TOP]

    # ---- background (opaque, 800x1280) ----
    bcols, bro, bcnt, bids, bals, _ = encode_image(bg, max_colors=16, opaque=True)
    s, nruns = img_struct("oobe_bg", bcols, bro, bcnt, bids, bals, OOBE_ENCODE_W, OOBE_ENCODE_H)
    parts.append("/* shared background: H7 OOBE orb art, darkened/blue-tinted, 1600x2560 */\n" + s + "\n")
    stats.append("oobe_bg,bg,%d,%d,%d,%d,%d" % (OOBE_ENCODE_W, OOBE_ENCODE_H, len(bcols), nruns,
                 4 * len(bro) + 3 * nruns))

    # ---- sprites ----
    for name, im in sprites.items():
        cols, ro, cnt, ids, als, q = encode_image(im, max_colors=32, opaque=False)
        s, nruns = img_struct("oobe_img_%s" % name, cols, ro, cnt, ids, als, im.width, im.height)
        parts.append("/* sprite: %s (%dx%d) */\n%s\n" % (name, im.width, im.height, s))
        stats.append("%s,sprite,%d,%d,%d,%d,%d" % (name, im.width, im.height, len(cols),
                     nruns, 4 * len(ro) + 3 * nruns))

    # ---- views ----
    views = build_views(sprites)
    emit_previews(bg, sprites, views)
    parts.append("/* element view tables (top-left positions in 1600x2560 space) */\n")
    for key, elems in views.items():
        parts.append("static const oobe_elem_t oobe_view_%s[] = {" % key)
        for nm, x, y in elems:
            parts.append("    { &oobe_img_%s, %d, %d }," % (nm, x, y))
        parts.append("    { 0, 0, 0 },")
        parts.append("};")
        parts.append("")
    parts.append("static const oobe_elem_t *const oobe_views_lang[2] = "
                 "{ oobe_view_lang_zh, oobe_view_lang_en };")
    parts.append("static const oobe_elem_t *const oobe_views_net[4] = "
                 "{ oobe_view_net_0, oobe_view_net_1, oobe_view_net_2, oobe_view_net_3 };")
    parts.append("static const oobe_elem_t *const oobe_views_done[2] = "
                 "{ oobe_view_done_zh, oobe_view_done_en };")
    parts.append("")

    # ---- overlay sprites handled by the renderer ----
    # ---- all-images table (offline verification / optional iteration) ----
    all_names = ["oobe_bg"] + ["oobe_img_%s" % nm for nm in sprites.keys()]
    parts.append("static const oobe_img_t *const oobe_all_images[] = {")
    for nm in all_names:
        parts.append("    &%s," % nm)
    parts.append("    0,")
    parts.append("};")
    parts.append("#define OOBE_IMAGE_COUNT (sizeof(oobe_all_images) / sizeof(oobe_all_images[0]) - 1)")
    parts.append("")
    parts.append("/* overlay sprites drawn by the renderer on top of every page */")
    for nm in ("topbar", "hint_auto", "hint_touch", "powered", "toast"):
        parts.append("#define OOBE_OVL_%s (&oobe_img_%s)" % (nm.upper(), nm))
    parts.append("")

    # ---- hit rects ----
    parts.append("static const oobe_hit_t oobe_hits[] = {")
    for name, page, x, y, w, h in LAYOUT["hits"]:
        parts.append("    { %d, %d, %d, %d, OOBE_HIT_%s, %d }," % (x, y, w, h, name, page))
    parts.append("};")
    parts.append("#define OOBE_HIT_COUNT (sizeof(oobe_hits) / sizeof(oobe_hits[0]))")
    parts.append("")
    parts.append("/* runtime positions of the overlays (UI space) */")
    parts.append("#define OOBE_TOPBAR_X 0")
    parts.append("#define OOBE_TOPBAR_Y 90")
    parts.append("#define OOBE_DOTS_Y %d" % LAYOUT["dots_y"])
    parts.append("#define OOBE_HINT_Y %d" % LAYOUT["hint_y"])
    parts.append("#define OOBE_POWERED_Y %d" % LAYOUT["powered_y"])
    parts.append("#define OOBE_DEBUG_Y %d" % LAYOUT["debug_y"])
    parts.append("#define OOBE_TOAST_X ((OOBE_UI_W - 1040) / 2)")
    parts.append("#define OOBE_TOAST_Y 1890")
    parts.append("")
    parts.append("#endif /* B0_OOBE_UI_ASSETS_H */")

    with open(OUT_H, "w", encoding="utf-8") as fh:
        fh.write("\n".join(parts) + "\n")
    with open(STATS, "w", encoding="utf-8") as fh:
        fh.write("\n".join(stats) + "\n")
    print("wrote %s" % OUT_H)
    print("\n".join(stats))
    print("total header bytes:", os.path.getsize(OUT_H))


if __name__ == "__main__":
    emit()

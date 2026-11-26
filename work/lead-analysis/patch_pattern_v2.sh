#!/bin/bash
# ds29: clearer geometry test pattern (3 horizontal bands + big labels + moving marker).
set -eu
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/fb_screen.h
python3 - "$F" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
start = s.index('/* big geometry test pattern: 4 coloured quadrants + border + labels */')
end = s.index('static void fb_render_frame(')
new = '''/* diagnostic test pattern: 3 horizontal colour bands with big labels,
 * white border, centre cross and a moving marker (position = sec). */
static void fb_test_pattern(struct fb_screen *s, int sec) {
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

'''
s = s[:start] + new + s[end:]
s = s.replace('fb_test_pattern(&cur);', 'fb_test_pattern(&cur, sec);')
p.write_text(s)
print("test pattern v2 patched")
PY
grep -n 'fb_test_pattern' "$F" | head

#!/bin/bash
# Integrate G4 self-drawn H7 splash frame into fb_screen.h, then build ds94 image.
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
SF=$P/work/graphics-line/software-fallback
H=$P/work/boot-image/h7

cp "$SF/data/splash_section.h" "$H/splash_section.h"
ls -l "$H/splash_section.h"

python3 - "$H/fb_screen.h" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) include splash after fb_u2s()
anchor = '''    out[n] = 0;
    return n;
}'''
idx = s.find(anchor)
assert idx >= 0, "fb_u2s end not found"
# insert after the first occurrence that follows 'static int fb_u2s'
u2s = s.find('static int fb_u2s')
assert u2s >= 0 and u2s < idx
insert_at = idx + len(anchor)
inc = '''

/* ---- G4 self-drawn H7 first frame (fallback; no GPU / no H7 libs) ---- */
#include "splash_section.h"'''
s = s[:insert_at] + inc + s[insert_at:]

# 2) splash branch at start of fb_render_frame (after kmsg collection)
anchor2 = '''    static char tailbuf[20000];
    i64 n = fb_read_tail(fb_kmsg_path, tailbuf, sizeof(tailbuf));
    fb_collect(tailbuf, n, 1);
    if (g_nlines < 10) fb_collect(tailbuf, n, 0);'''
assert anchor2 in s, "fb_render_frame kmsg block not found"
branch = anchor2 + '''

    if (sec < SPLASH_SECONDS) {
        fb_splash_draw(s);
        fb_splash_overlay(s, sec, ps->total, ps->alive);
        return;
    }'''
s = s.replace(anchor2, branch, 1)

# 3) extra snapshot at sec==7 into a dedicated file (for pixel check)
anchor3 = '''        if (sec == 5 || sec == 30 || sec == 90 || sec == 150 || sec == 240)
            fb_dump_ppm(&cur, fb_snap_path);'''
assert anchor3 in s, "snapshot condition not found"
new3 = '''        if (sec == 5 || sec == 30 || sec == 90 || sec == 150 || sec == 240)
            fb_dump_ppm(&cur, fb_snap_path);
        if (sec == 7)
            fb_dump_ppm(&cur, "/cache/h7-bringup/fb-snap-splash.ppm");'''
s = s.replace(anchor3, new3, 1)
p.write_text(s)
print("fb_screen.h patched with splash")
PY
grep -n 'splash_section\|FB_SPLASH\|fb-snap-splash' "$H/fb_screen.h" | head

cd "$P"
bash work/harness-v2/tools/build_probe_image.sh --tag ds94 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v75.c 2>&1 | tail -4

#!/bin/bash
# Patch fb_screen.h: correct stride, force FBIOPUT_VSCREENINFO, unblank, earlier snapshots.
set -eu
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/fb_screen.h
python3 - "$F" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

s = s.replace('#define FBIOGET_FSCREENINFO 0x4602',
              '#define FBIOGET_FSCREENINFO 0x4602\n#define FBIOPUT_VSCREENINFO 0x4601\n#define FBIOBLANK 0x4611')

old = '''    i64 rv = sys4(SYS_ioctl, fd, FBIOGET_VSCREENINFO, (i64)vbuf, 0);
    i64 rf = sys4(SYS_ioctl, fd, FBIOGET_FSCREENINFO, (i64)fbuf, 0);
    mlog("fb var ret", rv);
    mlog("fb fix ret", rf);
    i64 xres = fb_rd32(vbuf, 0), yres = fb_rd32(vbuf, 4), bpp = fb_rd32(vbuf, 24);
    i64 line_length = fb_rd32(fbuf, 48);
    i64 smem_len = fb_rd32(fbuf, 24);
    mlog("fb xres", xres);
    mlog("fb yres", yres);
    mlog("fb bpp", bpp);
    mlog("fb stride", line_length);
    if (xres <= 0 || yres <= 0 || bpp <= 0) { mlog("fb bad geo", 0); sys1(SYS_close, fd); return; }
    if (line_length <= 0) line_length = xres * bpp / 8;
    if (smem_len <= 0) smem_len = line_length * yres;'''
assert old in s, "geometry block not found"
new = '''    i64 rv = sys4(SYS_ioctl, fd, FBIOGET_VSCREENINFO, (i64)vbuf, 0);
    i64 rf = sys4(SYS_ioctl, fd, FBIOGET_FSCREENINFO, (i64)fbuf, 0);
    mlog("fb var ret", rv);
    mlog("fb fix ret", rf);
    i64 xres = fb_rd32(vbuf, 0), yres = fb_rd32(vbuf, 4), bpp = fb_rd32(vbuf, 24);
    i64 line_length = fb_rd32(fbuf, 48);
    i64 smem_len = fb_rd32(fbuf, 24);
    i64 smem_lo = fb_rd32(fbuf, 16);
    mlog("fb xres", xres);
    mlog("fb yres", yres);
    mlog("fb bpp", bpp);
    mlog("fb stride_rep", line_length);
    mlog("fb smem_len", smem_len);
    mlog("fb smem_lo", smem_lo);
    if (xres <= 0 || yres <= 0 || bpp <= 0) { mlog("fb bad geo", 0); sys1(SYS_close, fd); return; }
    /* the driver reports a bogus line_length (128) before a proper modeset:
     * force our own var screeninfo and use xres*4 as stride. */
    fb_wr32(vbuf, 8, (unsigned int)xres);   /* xres_virtual */
    fb_wr32(vbuf, 12, (unsigned int)yres);  /* yres_virtual */
    fb_wr32(vbuf, 16, 0);                   /* xoffset */
    fb_wr32(vbuf, 20, 0);                   /* yoffset */
    fb_wr32(vbuf, 24, 32);                  /* bits_per_pixel */
    fb_wr32(vbuf, 100, 0);                  /* activate = FB_ACTIVATE_NOW */
    i64 rp = sys4(SYS_ioctl, fd, FBIOPUT_VSCREENINFO, (i64)vbuf, 0);
    mlog("fb put var", rp);
    i64 rb = sys4(SYS_ioctl, fd, FBIOBLANK, 0, 0);   /* FB_BLANK_UNBLANK */
    mlog("fb unblank", rb);
    line_length = xres * 4;
    smem_len = line_length * yres;
    mlog("fb use stride", line_length);'''
s = s.replace(old, new, 1)

# earlier snapshots
s = s.replace('if (sec == 8 || sec == 40 || sec == 90 || sec == 150 || sec == 240)',
              'if (sec == 3 || sec == 30 || sec == 90 || sec == 150 || sec == 240)')
p.write_text(s)
print("fb_screen.h patched")
PY
grep -n 'fb use stride\|FBIOPUT\|FBIOBLANK' "$F" | head

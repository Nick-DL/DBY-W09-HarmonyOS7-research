#!/bin/bash
# Patch fb_screen.h: dump SDE crtc fence/status to /cache for diagnostics.
set -eu
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/fb_screen.h
python3 - "$F" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

anchor = '/* ---------------- H7 process summary (services / zombies) ---------------- */'
idx = s.index(anchor)
dbg = '''/* ---------------- SDE/DRM debug dump ---------------- */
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
    hdr[hi++] = ' '; hdr[hi++] = '='; hdr[hi++] = '='; hdr[hi++] = '='; hdr[hi++] = '\\n';
    sys3(SYS_write, fd, (i64)hdr, hi);
    for (int k = 0; k < 4; k++) {
        int f = open_rd(paths[k]);
        if (f < 0) { sys3(SYS_write, fd, (i64)"<open fail>\\n", 12); continue; }
        char b[1024];
        for (;;) {
            i64 n = sys3(SYS_read, f, (i64)b, 1023);
            if (n <= 0) break;
            sys3(SYS_write, fd, (i64)b, n);
        }
        sys3(SYS_write, fd, (i64)"\\n", 1);
        sys1(SYS_close, f);
    }
    sys1(SYS_fsync, fd);
    sys1(SYS_close, fd);
}

'''
s = s[:idx] + dbg + s[idx:]

old = '''        if (use_drm) {
            fb_drm_dirty(&drm, drm.next);
            fb_drm_flip(&drm);
        }'''
new = '''        if (use_drm) {
            fb_drm_dirty(&drm, drm.next);
            fb_drm_flip(&drm);
            if ((sec % 5) == 0) fb_debug_dump(sec);
        }'''
assert old in s
s = s.replace(old, new, 1)
p.write_text(s)
print("fb debug dump patched")
PY
grep -n 'fb_debug_dump\|fb-debug' "$F" | head

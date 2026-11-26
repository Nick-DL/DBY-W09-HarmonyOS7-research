#!/bin/bash
# 1) remove the startup RGB test-pattern page (show the log screen immediately)
# 2) v57 = v56 + PID1 fd/fdinfo dump in the logger snapshots
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
python3 - "$H/fb_screen.h" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
old = '''        if (sec < 60) {
            fb_test_pattern(&cur, sec);
        } else {
            fb_render_frame(&cur, sec, geo, &ps);
        }'''
new = '''        fb_render_frame(&cur, sec, geo, &ps);'''
assert old in s
s = s.replace(old, new, 1)
# keep the now-unused helper from warning noise
s = s.replace('static void fb_test_pattern(struct fb_screen *s, int sec) {',
              '__attribute__((unused)) static void fb_test_pattern(struct fb_screen *s, int sec) {', 1)
p.write_text(s)
print("fb_screen.h: test pattern removed")
PY
cp "$H/h7_preinit_v56.c" "$H/h7_preinit_v57.c"
python3 - "$H/h7_preinit_v57.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

anchor = 'static void dump_child_stacks(int snap) {'
helper = '''/* dump PID1's open fds + fdinfo (epoll watch list) to the snapshot file */
static void dump_pid1_fds(int snap) {
    if (snap < 0) return;
    char path[64];
    char buf[512];
    write_cstr(snap, "=== PID1 FDS ===\\n");
    for (int fd = 0; fd < 64; fd++) {
        int pi = 0;
        const char *pre = "/proc/1/fd/";
        while (*pre) path[pi++] = *pre++;
        char num[16]; int ni = 0; int q = fd;
        if (q == 0) num[ni++] = '0';
        while (q > 0) { num[ni++] = (char)('0' + (q % 10)); q /= 10; }
        while (ni > 0) path[pi++] = num[--ni];
        path[pi] = 0;
        i64 n = sys4(SYS_readlinkat, AT_FDCWD, (i64)path, (i64)buf, 255);
        if (n <= 0) continue;
        buf[n < 255 ? n : 255] = 0;
        write_cstr(snap, "FD ");
        write_int(snap, fd);
        write_cstr(snap, " -> ");
        sys3(SYS_write, snap, (i64)buf, n);
        write_cstr(snap, "\\n");
    }
    write_cstr(snap, "=== PID1 FDINFO ===\\n");
    for (int fd = 0; fd < 64; fd++) {
        int pi = 0;
        const char *pre = "/proc/1/fdinfo/";
        while (*pre) path[pi++] = *pre++;
        char num[16]; int ni = 0; int q = fd;
        if (q == 0) num[ni++] = '0';
        while (q > 0) { num[ni++] = (char)('0' + (q % 10)); q /= 10; }
        while (ni > 0) path[pi++] = num[--ni];
        path[pi] = 0;
        int f = open_rd(path);
        if (f < 0) continue;
        i64 n = sys3(SYS_read, f, (i64)buf, 500);
        sys1(SYS_close, f);
        if (n <= 0) continue;
        write_cstr(snap, "-- fd ");
        write_int(snap, fd);
        write_cstr(snap, " --\\n");
        sys3(SYS_write, snap, (i64)buf, n > 500 ? 500 : n);
        write_cstr(snap, "\\n");
    }
}

'''
s = s.replace(anchor, helper + anchor, 1)

anchor2 = '            if ((elapsed_ms % 10000) == 0 && snap >= 0) dump_child_stacks(snap);'
assert anchor2 in s
s = s.replace(anchor2, anchor2 + '\n            if ((elapsed_ms % 10000) == 0 && snap >= 0) dump_pid1_fds(snap);', 1)
p.write_text(s)
print("v57 written")
PY
grep -n 'dump_pid1_fds\|fb_render_frame(&cur' "$H/h7_preinit_v57.c" "$H/fb_screen.h" | head

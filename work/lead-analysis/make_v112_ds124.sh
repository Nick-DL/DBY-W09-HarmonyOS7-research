#!/bin/bash
# v112 = v75 + read ONLY /usr/system/lib64/platformsdk/libhdi.z.so (a symlink into
# chipset-sdk-sp). Test whether the symlink path read is what triggers the reset.
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
H=$P/work/boot-image/h7
cp "$H/h7_preinit_v75.c" "$H/h7_preinit_v112.c"
python3 - "$H/h7_preinit_v112.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
anchor = 'static void mlog(const char *tag, i64 val)'
i = s.index(anchor)
j = s.index('\n}\n', i) + 3
block = r'''
static int g_oobe_preopened_fd = -1;

/* v112: read ONLY the platformsdk symlink path */
static void erofs_symlink_probe(void)
{
    i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
    if (pid == 0) {
        i64 slept = 0;
        while (slept < 5000) {
            struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
            ts.tv_sec = 0; ts.tv_nsec = 100 * 1000 * 1000;
            sys3(SYS_nanosleep, (i64)&ts, 0, 0);
            slept += 100;
        }
        const char *path = "/usr/system/lib64/platformsdk/libhdi.z.so";
        int fd = (int)sys4(SYS_openat, AT_FDCWD, (i64)path, O_RDONLY, 0);
        mlog("v112 sym open", fd);
        if (fd >= 0) {
            char buf[4096];
            i64 off = 0;
            for (;;) {
                i64 n = sys4(67, fd, (i64)buf, 4096, off);
                if (n <= 0) break;
                off += n;
                if ((off % 16384) == 0) mlog("v112 sym off", off);
                if (off > (i64)4 * 1024 * 1024) break;
            }
            mlog("v112 sym total", off);
            sys1(SYS_close, fd);
        }
        mlog("v112 sym done", 1);
        sys1(SYS_exit, 0);
    }
    mlog("v112 probe pid", pid);
}

'''
s = s[:j] + block + s[j:]
marker = '    /* DRM/framebuffer live-log child'
k = s.index(marker)
s = s[:k] + '    /* v112: erofs symlink read probe */\n    erofs_symlink_probe();\n\n' + s[k:]
p.write_text(s)
print("v112 written")
PY
grep -n 'erofs_symlink_probe' "$H/h7_preinit_v112.c" | head

cd "$P"
bash work/harness-v2/tools/build_probe_image.sh --tag ds124 \
  --plan work/lead-analysis/plans/ds123.txt --deadman 60 --allow-overrun \
  --base work/boot-image/h7/h7_preinit_v112.c 2>&1 | tail -4

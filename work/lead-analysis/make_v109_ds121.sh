#!/bin/bash
# v109 = v75 + a child that reads the suspicious erofs file(s) directly at 5s (no render).
# If reading /system/lib64/chipset-sdk-sp/libhdi.z.so resets the device, the trigger is an
# erofs/overlay kernel path, not render itself.
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
H=$P/work/boot-image/h7
cp "$H/h7_preinit_v75.c" "$H/h7_preinit_v109.c"
python3 - "$H/h7_preinit_v109.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

anchor = 'static void mlog(const char *tag, i64 val)'
i = s.index(anchor)
j = s.index('\n}\n', i) + 3
block = r'''
/* v109: erofs read probe — read the suspicious H7 libs directly from the mounted donor */
static void erofs_read_probe(void)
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
        char buf[4096];
        const char *paths[2];
        paths[0] = "/usr/system/lib64/chipset-sdk-sp/libhdi.z.so";
        paths[1] = "/usr/system/lib64/platformsdk/libhdi.z.so";
        for (int pi = 0; pi < 2; pi++) {
            int fd = (int)sys4(SYS_openat, AT_FDCWD, (i64)paths[pi], O_RDONLY, 0);
            mlog(pi == 0 ? "erofs hdi open0" : "erofs hdi open1", fd);
            if (fd < 0) continue;
            i64 total = 0;
            for (;;) {
                i64 n = sys3(SYS_read, fd, (i64)buf, 4096);
                if (n <= 0) break;
                total += n;
                if (total > 4 * 1024 * 1024) break;
            }
            mlog(pi == 0 ? "erofs hdi read0" : "erofs hdi read1", total);
            sys1(SYS_close, fd);
        }
        mlog("erofs read probe done", 1);
        sys1(SYS_exit, 0);
    }
    mlog("erofs read probe pid", pid);
}

'''
s = s[:j] + block + s[j:]

marker = '    /* DRM/framebuffer live-log child'
k = s.index(marker)
s = s[:k] + '    /* v109: erofs read probe */\n    erofs_read_probe();\n\n' + s[k:]
p.write_text(s)
print("v109 written")
PY
grep -n 'erofs_read_probe\|erofs hdi' "$H/h7_preinit_v109.c" | head

cd "$P"
bash work/harness-v2/tools/build_probe_image.sh --tag ds121 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v109.c 2>&1 | tail -4

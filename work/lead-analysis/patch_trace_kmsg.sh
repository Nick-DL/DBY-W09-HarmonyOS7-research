#!/bin/bash
# add /dev/kmsg mirror to the render trace preload (robust against cache write loss)
set -eu
T=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/lead-render-trace/render_trace.c
python3 - "$T" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
old = '''static i64 g_logfd = -1;'''
new = '''static i64 g_logfd = -1;
static i64 g_kmsgfd = -1;'''
assert old in s
s = s.replace(old, new, 1)
old2 = '''    sys3(SYS_write, g_logfd, (i64)buf, n);
    sys1(82 /*fsync*/, g_logfd);
}'''
new2 = '''    sys3(SYS_write, g_logfd, (i64)buf, n);
    sys1(82 /*fsync*/, g_logfd);
    if (g_kmsgfd < 0) {
        g_kmsgfd = sys4(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", O_WRONLY | O_CLOEXEC, 0, 0);
    }
    if (g_kmsgfd >= 0) {
        char kb[300];
        int i = 0;
        const char *tag = "RT: ";
        while (tag[i]) { kb[i] = tag[i]; i++; }
        int j = 0;
        while (j < n && i < (int)sizeof(kb) - 2) { kb[i++] = buf[j++]; }
        kb[i++] = '\\n';
        sys3(SYS_write, g_kmsgfd, (i64)kb, i);
    }
}'''
assert old2 in s
s = s.replace(old2, new2, 1)
p.write_text(s)
print("trace: kmsg mirror added")
PY
cd "$(dirname "$T")"
clang --target=aarch64-linux-gnu -shared -fPIC -nostdlib -O2 -o librender_trace.so render_trace.c
ls -l librender_trace.so

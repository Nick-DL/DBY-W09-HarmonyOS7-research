#!/bin/bash
# patch trace preload: constructor marker + more hooks; patch v81 -> v82 for log fd
# opened before chroot (fixes missing service logs after chroot).
set -eu
T=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/lead-render-trace/render_trace.c
python3 - "$T" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# constructor marker + init
anchor = 'i64 openat(i64 dirfd, const char *path, i64 flags, i64 mode)'
assert anchor in s
ctor = '''__attribute__((constructor)) static void trace_init(void)
{
    i64 pid = 0;
    char *q = g_line;
    put(&q, "TRACE-LOADED pid=", 17);
    puti(&q, pid, 8);
    put(&q, "\\n", 1);
    emit(g_line, (int)(q - g_line));
}

''' + anchor
s = s.replace(anchor, ctor, 1)

# extra hooks: fopen, open64, dlopen, newfstatat, faccessat
extra = '''
i64 open64(const char *path, i64 flags, i64 mode)
{
    return openat(AT_FDCWD, path, flags, mode);
}

i64 newfstatat(i64 dirfd, const char *path, i64 buf, i64 flags)
{
    i64 r = sys4(79 /*newfstatat*/, dirfd, (i64)path, buf, flags);
    i64 tid = sys1(SYS_gettid, 0);
    char *p = g_line; char *end = g_line + sizeof(g_line) - 2;
    puti(&p, tid, 8); put(&p, " S ", 3);
    int room = (int)(end - p) - 40;
    put(&p, path, room > 0 ? room : 0);
    put(&p, " ret=", 5); puti(&p, r, 12); put(&p, "\\n", 1);
    emit(g_line, (int)(p - g_line));
    return r;
}

i64 faccessat(i64 dirfd, const char *path, i64 mode, i64 flags)
{
    i64 r = sys4(269 /*faccessat*/, dirfd, (i64)path, mode, flags);
    i64 tid = sys1(SYS_gettid, 0);
    char *p = g_line; char *end = g_line + sizeof(g_line) - 2;
    puti(&p, tid, 8); put(&p, " A ", 3);
    int room = (int)(end - p) - 40;
    put(&p, path, room > 0 ? room : 0);
    put(&p, " ret=", 5); puti(&p, r, 12); put(&p, "\\n", 1);
    emit(g_line, (int)(p - g_line));
    return r;
}
'''
s = s.rstrip() + extra
p.write_text(s)
print("trace patched")
PY
cd "$(dirname "$T")"
clang --target=aarch64-linux-gnu -shared -fPIC -nostdlib -O2 -o librender_trace.so render_trace.c
ls -l librender_trace.so

# ---- preinit v82: open service log before chroot, then dup2 after chroot ----
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v81.c" "$H/h7_preinit_v82.c"
python3 - "$H/h7_preinit_v82.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# open log before chroot
old = '''                sys1(SYS_chroot, (i64)"/usr");
                sys1(SYS_chdir, (i64)"/");
                sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev/dri", 0755);'''
assert old in s
new = '''                int lf;
                if (si == 0) lf = open_wr("/mnt/cache/h7-bringup/root-samgr.log");
                else lf = open_wr("/mnt/cache/h7-bringup/root-render.log");
                sys1(SYS_chroot, (i64)"/usr");
                sys1(SYS_chdir, (i64)"/");
                sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev/dri", 0755);'''
s = s.replace(old, new, 1)

# remove later open (after chroot) and dup2 using pre-opened fd
old2 = '''                int lf = open_wr(si == 0 ? "/mnt/cache/h7-bringup/root-samgr.log"
                                        : "/mnt/cache/h7-bringup/root-render.log");
                if (lf >= 0) { sys3(24, lf, 1, 0); sys3(24, lf, 2, 0); }'''
assert old2 in s
new2 = '''                if (lf >= 0) { sys3(24, lf, 1, 0); sys3(24, lf, 2, 0); }'''
s = s.replace(old2, new2, 1)
p.write_text(s)
print("v82 written")
PY
grep -n 'root-render.log' "$H/h7_preinit_v82.c" | head

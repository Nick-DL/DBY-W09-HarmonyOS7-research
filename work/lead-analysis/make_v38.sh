#!/bin/bash
# v38: REAL /dev/urandom etc inside the H7 root (the fake 1:3 nodes made every
# C++ service abort with "random_device got EOF").
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v37.c" "$H/h7_preinit_v38.c"
python3 - "$H/h7_preinit_v38.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) remove the fake entries we added to the fakes[] list
for path in ['"/usr/dev/urandom",\n', '"/usr/dev/random",\n', '"/usr/dev/null",\n',
             '"/usr/dev/zero",\n', '"/usr/dev/full",\n', '"/usr/dev/tty",\n',
             '"/usr/dev/ptmx",\n', '"/usr/dev/console",\n']:
    pass
# fakes entries are indented with 12 spaces
for name in ["urandom", "random", "null", "zero", "full", "tty", "ptmx", "console"]:
    s = s.replace('            "/usr/dev/%s",\n' % name, '')
s = s.replace('const char *fakes[22] = {', 'const char *fakes[14] = {')
s = s.replace('mlog("fake dev nodes", 22);', 'mlog("fake dev nodes", 14);')

# 2) after the fake-node loop, create REAL device nodes in /usr/dev
anchor = '''        mlog("fake dev nodes", 14);
    }'''
assert anchor in s
real = '''        mlog("fake dev nodes", 14);
    }
    /* real device nodes inside the H7 root: without a working urandom every
     * libc++ service aborts in random_device and dies. */
    {
        struct { const char *path; int maj; int min; int mode; } rn[] = {
            {"/usr/dev/urandom", 1, 9, 0666},
            {"/usr/dev/random", 1, 8, 0666},
            {"/usr/dev/null", 1, 3, 0666},
            {"/usr/dev/zero", 1, 5, 0666},
            {"/usr/dev/full", 1, 7, 0666},
            {"/usr/dev/tty", 5, 0, 0666},
            {"/usr/dev/ptmx", 5, 2, 0666},
            {"/usr/dev/console", 5, 1, 0600},
        };
        int ok = 0;
        for (int i = 0; i < 8; i++) {
            sys3(SYS_unlinkat, AT_FDCWD, (i64)rn[i].path, 0);
            i64 r = sys4(SYS_mknodat, AT_FDCWD, (i64)rn[i].path,
                         S_IFCHR | rn[i].mode, makedev(rn[i].maj, rn[i].min));
            if (r == 0) ok++;
        }
        mlog("real dev nodes ok", ok);
    }'''
s = s.replace(anchor, real, 1)
p.write_text(s)
print("v38 written")
PY
grep -n 'real dev nodes ok\|const char \*fakes' "$H/h7_preinit_v38.c" | head

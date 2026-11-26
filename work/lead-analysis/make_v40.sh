#!/bin/bash
# v40:
#  - binder node must be binderfs "binder" = char 484:1 (was 484:0 = binder-control!)
#  - neutralise boot_detector.cfg (H7 boot-failure reboot paths)
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v39.c" "$H/h7_preinit_v40.c"
python3 - "$H/h7_preinit_v40.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) binder 484:0 -> 484:1, add hwbinder/vndbinder
old = '''            {"/usr/dev/binder", 484, 0, 0666},'''
new = '''            {"/usr/dev/binder", 484, 1, 0666},
            {"/usr/dev/hwbinder", 484, 2, 0666},
            {"/usr/dev/vndbinder", 484, 3, 0666},'''
assert old in s
s = s.replace(old, new, 1)
s = s.replace('for (int i = 0; i < 9; i++) {', 'for (int i = 0; i < 11; i++) {')

# 2) neutralise boot_detector.cfg in the overlay upper dir
anchor = 'static void mask_cfg_dirs(void) {'
helper = '''/* replace an H7 cfg in the overlay upper dir with a neutral one */
static void neutralise_cfg(const char *name) {
    char path[160];
    int n = 0;
    const char *pre = "/mnt/ovl/upper/system/etc/init/";
    while (*pre) path[n++] = *pre++;
    const char *q = name;
    while (*q) path[n++] = *q++;
    path[n] = 0;
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/etc/init", 0755);
    int fd = open_wr(path);
    if (fd < 0) { mlog("neutralise cfg fail", fd); return; }
    const char *body = "{\\"jobs\\":[],\\"services\\":[]}\\n";
    sys3(SYS_write, fd, (i64)body, slen(body));
    sys1(SYS_fsync, fd);
    sys1(SYS_close, fd);
    mlog("neutralised cfg", 1);
}

'''
s = s.replace(anchor, helper + anchor, 1)

anchor2 = '    mask_cfg_dirs();'
assert anchor2 in s
s = s.replace(anchor2, '    neutralise_cfg("boot_detector.cfg");\n' + anchor2, 1)
p.write_text(s)
print("v40 written")
PY
grep -n '484, 1\|neutralise_cfg' "$H/h7_preinit_v40.c" | head

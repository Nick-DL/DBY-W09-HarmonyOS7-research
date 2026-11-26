#!/bin/bash
# v44: cfg overrides must be written through the MERGED overlay path
# (/usr/system/etc/init/...), not the raw upperdir (/mnt/ovl/upper/...):
# direct upperdir writes are not guaranteed to be seen by a live overlayfs.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v43.c" "$H/h7_preinit_v44.c"
python3 - "$H/h7_preinit_v44.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) override_cfg_drop: write through merged path
s = s.replace('    const char *pre2 = "/mnt/ovl/upper/system/etc/init/";',
              '    const char *pre2 = "/usr/system/etc/init/";')
# its mkdir is not needed for merged path; keep harmless (creates dir in upper only)
# 2) neutralise_cfg: write through merged path
s = s.replace('    const char *pre = "/mnt/ovl/upper/system/etc/init/";',
              '    const char *pre = "/usr/system/etc/init/";')
s = s.replace('    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/etc/init", 0755);',
              '    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/system/etc/init", 0755);')

# 3) read-back verification in neutralise_cfg
old = '''    sys1(SYS_fsync, fd);
    sys1(SYS_close, fd);
    mlog("neutralised cfg", 1);'''
new = '''    sys1(SYS_fsync, fd);
    sys1(SYS_close, fd);
    {
        char chk[256];
        i64 rn = read_path(path, chk, 255);
        mlog("neutralised cfg bytes", rn);
    }'''
assert old in s
s = s.replace(old, new, 1)
p.write_text(s)
print("v44 written")
PY
grep -n '"/usr/system/etc/init/"\|neutralised cfg bytes' "$H/h7_preinit_v44.c" | head

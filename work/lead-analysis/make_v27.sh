#!/bin/bash
# Regenerate v27 correctly: strip the whole fake-hilog block (bind + catcher spawn).
set -eu
BI=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image
cp "$BI/h7/h7_preinit_v26.c" "$BI/h7/h7_preinit_v27.c"
python3 - "$BI/h7/h7_preinit_v27.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
start = s.index('    /* fake hilog socket inside the new root */')
end = s.index('    /* logger child */', start)
new = '''    /* v27: do NOT bind a fake hilog socket: the real H7 hilogd must own
     * /dev/unix/socket/hilogInput; its logs then land under /data/log. */
    int sock = -1, dumpfd = -1, txtfd = -1;
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/unix", 0777);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/unix/socket", 0777);
    mlog("hilog fake socket disabled", 1);

'''
s = s[:start] + new + s[end:]
p.write_text(s)
print("v27 rewritten")
PY
grep -n 'hilog fake socket disabled\|if (sock >= 0)' "$BI/h7/h7_preinit_v27.c" | head

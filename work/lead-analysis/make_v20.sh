#!/bin/bash
set -eu
# v20 = v19 + mask /system/etc/init service-config directory.
cp /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/h7_preinit_v19.c /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/h7_preinit_v20.c
python3 - <<'PY'
import pathlib
p = pathlib.Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/h7_preinit_v20.c')
s = p.read_text()
anchor = '    /* BISECT 3: replace the donor init.cfg with a minimal one so that no'
ins = '''    /* BISECT 4: mask the service-config directory so no donor services start. */
    {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/system/etc/init", 0755);
        mlog("mask sys init dir", mount_retry("tmpfs", "/usr/system/etc/init", "tmpfs", 0, "size=1m,mode=0755", "mask sys init dir"));
    }
'''
s = s.replace(anchor, ins + anchor)
p.write_text(s)
print("patched v20")
PY

#!/bin/bash
# v36: hide chipset/vendor/chip_prod init cfg dirs (core /system/etc/init only),
# so init no longer spawns the chipset sub-init that stalls the event loop.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v35.c" "$H/h7_preinit_v36.c"
python3 - "$H/h7_preinit_v36.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

anchor = '/* write a modified /system/etc/init.cfg into the overlay upper dir:'
helper = '''/* mount empty tmpfs over chipset-side init cfg dirs so H7 init only loads
 * the core (/system/etc/init) service configs.  The chipset sandbox sub-init
 * is spawned for those cfg jobs and its 40 s poll timeout is what stalls the
 * init event loop on this device. */
static void mask_cfg_dirs(void) {
    const char *dirs[4];
    dirs[0] = "/usr/chipset/etc/init";
    dirs[1] = "/usr/vendor/etc/init";
    dirs[2] = "/usr/chip_prod/etc/init";
    dirs[3] = "/usr/sys_prod/etc/init";
    for (int i = 0; i < 4; i++) {
        i64 r = sys6(SYS_mount, (i64)"tmpfs", (i64)dirs[i], (i64)"tmpfs", 0,
                     (i64)"size=1m,mode=0755", 0);
        mlog(dirs[i], r);
    }
}

'''
s = s.replace(anchor, helper + anchor, 1)

anchor2 = '    patch_init_cfg();'
assert anchor2 in s
s = s.replace(anchor2, '    mask_cfg_dirs();\n' + anchor2, 1)
p.write_text(s)
print("v36 written")
PY
grep -n 'mask_cfg_dirs' "$H/h7_preinit_v36.c" | head

#!/bin/bash
# v75 = v74 + late /dev permission & symlink fix for non-root H7 services:
#   kmsg 0666, binderfs nodes 0666 + /dev/binder symlinks, socket dir 0777.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v74.c" "$H/h7_preinit_v75.c"
python3 - "$H/h7_preinit_v75.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

anchor = '''            status_log("devrefresh_made", made);'''
assert anchor in s
add = '''            /* make the pseudo devices usable by non-root H7 services (samgr uid 5555 etc.) */
            const char *chmods[8];
            int modes[8];
            chmods[0] = "/usr/dev/kmsg";            modes[0] = 0666;
            chmods[1] = "/usr/dev/binderfs";        modes[1] = 0755;
            chmods[2] = "/usr/dev/binderfs/binder"; modes[2] = 0666;
            chmods[3] = "/usr/dev/binderfs/hwbinder"; modes[3] = 0666;
            chmods[4] = "/usr/dev/binderfs/vndbinder"; modes[4] = 0666;
            chmods[5] = "/usr/dev/dri/card0";       modes[5] = 0666;
            chmods[6] = "/usr/dev/unix";            modes[6] = 0755;
            chmods[7] = "/usr/dev/unix/socket";     modes[7] = 0777;
            for (int i = 0; i < 8; i++) {
                sys4(SYS_fchmodat, AT_FDCWD, (i64)chmods[i], modes[i], 0);
            }
            /* /dev/binder style symlinks into binderfs */
            const char *links[3];
            const char *targets[3];
            links[0] = "/usr/dev/binder";    targets[0] = "/dev/binderfs/binder";
            links[1] = "/usr/dev/hwbinder";  targets[1] = "/dev/binderfs/hwbinder";
            links[2] = "/usr/dev/vndbinder"; targets[2] = "/dev/binderfs/vndbinder";
            for (int i = 0; i < 3; i++) {
                sys3(SYS_unlinkat, AT_FDCWD, (i64)links[i], 0);
                sys3(36 /*SYS_symlinkat*/, (i64)targets[i], AT_FDCWD, (i64)links[i]);
            }
            status_log("devrefresh_perm", 1);
''' + anchor
s = s.replace(anchor, add, 1)
p.write_text(s)
print("v75 written")
PY
grep -n 'devrefresh_perm\|SYS_symlinkat' "$H/h7_preinit_v75.c" | head

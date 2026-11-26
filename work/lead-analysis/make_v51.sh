#!/bin/bash
# v51: ds43-equivalent (v36) + ONLY real /usr/dev/urandom+random (bisect the
# regression that made H7 reset at ~17.9s from v38 onwards).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v36.c" "$H/h7_preinit_v51.c"
python3 - "$H/h7_preinit_v51.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
anchor = '        mlog("fake dev nodes", 12);'
assert anchor in s
add = anchor + '''
    }
    /* bisect: only real urandom/random (everything else stays fake) */
    {
        const char *rn[2];
        rn[0] = "/usr/dev/urandom";
        rn[1] = "/usr/dev/random";
        int maj[2]; maj[0] = 1; maj[1] = 1;
        int min[2]; min[0] = 9; min[1] = 8;
        int ok = 0;
        for (int i = 0; i < 2; i++) {
            sys3(SYS_unlinkat, AT_FDCWD, (i64)rn[i], 0);
            i64 r = sys4(SYS_mknodat, AT_FDCWD, (i64)rn[i], S_IFCHR | 0666, makedev(maj[i], min[i]));
            if (r == 0) ok++;
        }
        mlog("real urandom nodes", ok);
    '''
s = s.replace(anchor, add, 1)
p.write_text(s)
print("v51 written")
PY
grep -n 'real urandom nodes' "$H/h7_preinit_v51.c"

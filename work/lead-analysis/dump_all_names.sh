#!/bin/bash
# ds36: dump all property names (12 chars) for each object batch.
set -eu
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/fb_screen.h
python3 - "$F" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
old_start = '        if (i < 6) {'
old_end = '        if (rp != 0) continue;'
i = s.index(old_start); j = s.index(old_end, i)
new = '''        if (i < 46) {
            mlog("drm2 getprop ret", rp);
            mlog("drm2 getprop pid", (i64)pr.prop_id);
            for (int z = 0; z < 12; z++) mlog("drm2 nz", (i64)(unsigned char)pr.name[z]);
            mlog("drm2 nend", 1);
        }
'''
s = s[:i] + new + s[j:]
p.write_text(s)
print("dump all names")
PY
grep -n 'drm2 nz' "$F" | head -3

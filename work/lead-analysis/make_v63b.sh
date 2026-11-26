#!/bin/bash
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
python3 - "$H/h7_preinit_v63.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
old = """            i64 r = stat_path(chk[i].p);
            mlog(st, r);
            status_log("stat", r);"""
assert old in s, "anchor not found"
new = """            char sbuf[128];
            for (int k = 0; k < 128; k++) sbuf[k] = 0;
            i64 r = sys4(79 /* SYS_newfstatat */, AT_FDCWD, (i64)chk[i].p, (i64)sbuf, 0);
            mlog(st, r);
            status_log("stat", r);"""
s = s.replace(old, new, 1)
p.write_text(s)
print("patched stat call")
PY
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image
sed -i 's/candidate-h7-ds70/candidate-h7-ds71/; s/h7-ds70/h7-ds71/; s/h7_preinit_v62/h7_preinit_v63/' build_h7_ds70.sh
cp build_h7_ds70.sh build_h7_ds71.sh
sed -i 's/\r$//' build_h7_ds71.sh
bash build_h7_ds71.sh 2>&1 | tail -6

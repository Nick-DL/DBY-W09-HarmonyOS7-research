#!/bin/bash
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
python3 - "$H/h7_preinit_v37.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
s = s.replace('sys2(SYS_nanosleep, (i64)&ts, 0);', 'sys3(SYS_nanosleep, (i64)&ts, 0, 0);')
s = s.replace('const char *fakes[12] = {', 'const char *fakes[22] = {')
s = s.replace('mlog("fake dev nodes", 12);', 'mlog("fake dev nodes", 22);')
p.write_text(s)
print("patched v37")
PY

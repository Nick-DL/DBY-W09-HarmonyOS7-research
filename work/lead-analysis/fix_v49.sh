#!/bin/bash
set -eu
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/h7_preinit_v49.c
python3 - "$F" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
s = s.replace('0x441 /*O_WRONLY|O_CREAT|O_APPEND*/, 0644, 0, 0, 0);',
              '0x441 /*O_WRONLY|O_CREAT|O_APPEND*/, 0644, 0, 0);')
s = s.replace('0x441, 0644, 0, 0, 0);', '0x441, 0644, 0, 0);')
p.write_text(s)
print("fixed openat args")
PY
grep -n '0x441' "$F" | head

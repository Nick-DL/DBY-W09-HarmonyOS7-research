#!/bin/bash
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()
old = "    for (int i = 0; i < 6; i++) { buf[k++] = ' '; k += i2s(buf + k, vals[i]); }"
new = """    for (int i = 0; i < 6; i++) {
        buf[k++] = ' ';
        char nb[24]; i2s(nb, vals[i]);
        for (const char *q = nb; *q; q++) buf[k++] = *q;
    }"""
if old in s:
    s = s.replace(old, new, 1)
    p.write_text(s)
    print('fixed')
else:
    print('pattern not found')
PY
bash build.sh 2>&1 | tail -4

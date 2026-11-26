#!/bin/bash
# Clean v27: delete leftover fake-hilog socket body between the new marker and logger child.
set -eu
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/h7_preinit_v27.c
python3 - "$F" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
a = s.index('    mlog("hilog fake socket disabled", 1);\n')
b = s.index('    /* logger child */', a)
s = s[:a] + '    mlog("hilog fake socket disabled", 1);\n\n' + s[b:]
p.write_text(s)
print("cleaned")
PY
clang -target aarch64-linux-gnu -nostdlib -static -O2 -fno-stack-protector -fno-builtin -ferror-limit=5 -fsyntax-only "$F" 2>&1 | head -10
echo "--- syntax OK?"

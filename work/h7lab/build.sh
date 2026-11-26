#!/bin/bash
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()
if '#define SYS_readlinkat' not in s:
    s = s.replace('#define SYS_setns 268', '#define SYS_setns 268\n#define SYS_readlinkat 78\n#define SYS_exit 93\n#define SYS_exit_group 94')
s = s.replace('SY4(95 /*readlinkat*/', 'SY4(SYS_readlinkat')
s = s.replace('    SY1(SYS_prctl, PR_SET_CHILD_SUBREAPER, 1, 0, 0); /* args: prctl(option, arg2,...) */\n    SY1(SYS_prctl, PR_SET_PDEATHSIG, 0, 0, 0);',
              '    SY3(SYS_prctl, PR_SET_CHILD_SUBREAPER, 1, 0);')
s = s.replace('if (sup_alive()) { print2("lab already up (supervisor pid: ", "?"); writes(1, NL); return 0; }',
              'if (sup_alive()) { print2("lab already up", 0); return 0; }')
p.write_text(s)
print('patched')
PY
clang -target aarch64-linux-gnu -nostdlib -static -O2 -fno-stack-protector -fno-builtin \
  -Wno-everything -fuse-ld=lld -Wl,-e,_start -o h7lab h7lab.c 2>&1 | head -40
ls -l h7lab
file h7lab 2>/dev/null || true

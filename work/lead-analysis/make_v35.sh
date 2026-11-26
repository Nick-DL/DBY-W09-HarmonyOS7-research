#!/bin/bash
# v35: also drop "mksandbox system" (sandbox chroot likely hides /system from init).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v34.c" "$H/h7_preinit_v35.c"
python3 - "$H/h7_preinit_v35.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
# change the needle to "mksandbox " and length accordingly
s = s.replace('    const char *needle = "mksandbox chipset";\n    i64 nl = 17;',
              '    const char *needle = "mksandbox ";\n    i64 nl = 10;')
# also match both sandbox commands by scanning for "mksandbox " prefix (already covers both)
p.write_text(s)
print("v35 written")
PY
grep -n 'const char \*needle' "$H/h7_preinit_v35.c" | head

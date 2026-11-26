#!/bin/bash
# v54: v50 (binderfs fix + status + real dev nodes + all cfg overrides)
#      + neutralise hilogd.cfg (hilogd is the service whose running triggers the
#        ~17.9s reset; ds60 proved killing only hilogd keeps the device stable).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v50.c" "$H/h7_preinit_v54.c"
python3 - "$H/h7_preinit_v54.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
anchor = '    neutralise_cfg("watchdog.cfg");'
assert anchor in s
s = s.replace(anchor, anchor + '\n    neutralise_cfg("hilogd.cfg");', 1)
p.write_text(s)
print("v54 written")
PY
grep -n 'hilogd.cfg' "$H/h7_preinit_v54.c" | head

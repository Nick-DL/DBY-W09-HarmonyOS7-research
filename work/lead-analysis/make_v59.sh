#!/bin/bash
# v59: stop rewriting ALL /system/etc/init/*.cfg (strip_critical_all truncated
# files >32KB and likely broke config parsing -> boot services never parsed).
# Keep only the small targeted neutralisations (boot_detector/watchdog/hilogd).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v58.c" "$H/h7_preinit_v59.c"
python3 - "$H/h7_preinit_v59.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
# remove the two global cfg-rewriting calls
for call in ['    strip_critical_all();\n', '    override_cfg_drop("samgr_standard.cfg", "\\"critical\\"");\n']:
    if call in s:
        s = s.replace(call, '', 1)
        print("removed:", call.strip())
    else:
        print("NOT FOUND:", call.strip())
p.write_text(s)
PY
grep -n 'strip_critical_all()\|override_cfg_drop("samgr' "$H/h7_preinit_v59.c" | head

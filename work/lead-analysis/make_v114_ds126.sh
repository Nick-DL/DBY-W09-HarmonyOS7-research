#!/bin/bash
# v114 = v113 with getdents64 syscall number fixed (61) + status_log diagnostics.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v113.c" "$H/h7_preinit_v114.c"
python3 - "$H/h7_preinit_v114.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
old = "i64 n = sys3(217 /*getdents64*/, df, (i64)dbuf, 4000);"
assert old in s, "wrong syscall line not found"
s = s.replace(old, "i64 n = sys3(SYS_getdents64, df, (i64)dbuf, 4000);", 1)

old2 = '''    mlog("plat links total", attempts);
    mlog("plat links copied", copied);'''
assert old2 in s
s = s.replace(old2, '''    mlog("plat links total", attempts);
    mlog("plat links copied", copied);
    status_log("plat_links_total", attempts);
    status_log("plat_links_copied", copied);''', 1)

old3 = '''    if (df < 0) { mlog("plat dir open fail", df); return; }'''
assert old3 in s
s = s.replace(old3, '''    if (df < 0) { mlog("plat dir open fail", df); status_log("plat_df", df); return; }
    status_log("plat_df", df);''', 1)
p.write_text(s)
print("v114 written")
PY
grep -n 'SYS_getdents64, df\|plat_links' "$H/h7_preinit_v114.c" | head

cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
bash work/harness-v2/tools/build_probe_image.sh --tag ds126 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v114.c 2>&1 | tail -4

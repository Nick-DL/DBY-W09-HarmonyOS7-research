#!/bin/bash
# v39:
#  - real /dev/binder node (char 484:0) instead of the fake 1:3 node
#    (samgr's IPCSkeleton::SetContextObject needs a working binder device)
#  - drop "start watchdog_service" from init.cfg (PMIC watchdog bark reset us)
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v38.c" "$H/h7_preinit_v39.c"
python3 - "$H/h7_preinit_v39.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) remove binder from the fake-node list (it must be a real binder device)
s = s.replace('            "/usr/dev/binder",\n', '')
s = s.replace('const char *fakes[14] = {', 'const char *fakes[13] = {')
s = s.replace('mlog("fake dev nodes", 14);', 'mlog("fake dev nodes", 13);')

# 2) add real binder node in the real-node table
old = '''            {"/usr/dev/console", 5, 1, 0600},
        };'''
new = '''            {"/usr/dev/console", 5, 1, 0600},
            {"/usr/dev/binder", 484, 0, 0666},
        };'''
assert old in s
s = s.replace(old, new, 1)
s = s.replace('for (int i = 0; i < 8; i++) {', 'for (int i = 0; i < 9; i++) {')

# 3) also drop "start watchdog_service" from the patched init.cfg
#    patch_init_cfg skips lines containing the needle; extend it to a 2-needle scan.
old2 = '''            int skip = 0;
            for (i64 k = start; k + nl <= start + len && !skip; k++) {
                int m = 1;
                for (i64 z = 0; z < nl; z++) if (buf[k + z] != needle[z]) { m = 0; break; }
                if (m) skip = 1;
            }'''
new2 = '''            int skip = 0;
            for (i64 k = start; k + nl <= start + len && !skip; k++) {
                int m = 1;
                for (i64 z = 0; z < nl; z++) if (buf[k + z] != needle[z]) { m = 0; break; }
                if (m) skip = 1;
            }
            {
                const char *needle2 = "start watchdog_service";
                i64 nl2 = 22;
                for (i64 k = start; k + nl2 <= start + len && !skip; k++) {
                    int m = 1;
                    for (i64 z = 0; z < nl2; z++) if (buf[k + z] != needle2[z]) { m = 0; break; }
                    if (m) skip = 1;
                }
            }'''
assert old2 in s
s = s.replace(old2, new2, 1)
p.write_text(s)
print("v39 written")
PY
grep -n 'start watchdog_service\|484, 0\|fakes\[13\]' "$H/h7_preinit_v39.c" | head

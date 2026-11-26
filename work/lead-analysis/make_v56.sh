#!/bin/bash
# v56: v54 (stable: hilogd disabled, real /dev, binderfs fix, no selinuxfs)
#      + stub libload_policy.z.so so H7 init's loadSelinuxPolicy command returns
#        success without actually loading the incompatible H7 policy.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v54.c" "$H/h7_preinit_v56.c"
python3 - "$H/h7_preinit_v56.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
anchor = '''        mlog("kick bytes", copy_file("/kick_pid1.so",
              "/mnt/ovl/upper/system/lib64/kick_pid1.so"));'''
assert anchor in s
add = anchor + '''
        mlog("loadpolicy stub bytes", copy_file("/libload_policy_stub.so",
              "/mnt/ovl/upper/system/lib64/libload_policy.z.so"));'''
s = s.replace(anchor, add, 1)
p.write_text(s)
print("v56 written")
PY
grep -n 'libload_policy' "$H/h7_preinit_v56.c" | head

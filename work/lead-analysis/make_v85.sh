#!/bin/bash
# v85 = v84 + mask the two original Kirin display VDI libraries too (0-byte bind mounts),
# so HDF passthrough cannot load any Kirin display VDI (tests panic candidate C2).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v84.c" "$H/h7_preinit_v85.c"
python3 - "$H/h7_preinit_v85.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
anchor = '''        mlog("mask maleoon", mv);
        status_log("mask_maleoon", mv);
    }'''
assert anchor in s
add = anchor + '''
    {
        i64 r1 = sys6(SYS_mount, (i64)"/empty",
                      (i64)"/usr/vendor/lib64/libdisplay_composer_vdi_impl.z.so",
                      0, 4096 /*MS_BIND*/, 0, 0);
        i64 r2 = sys6(SYS_mount, (i64)"/empty",
                      (i64)"/usr/vendor/lib64/passthrough/indirect/libdisplay_buffer_vdi_impl.z.so",
                      0, 4096, 0, 0);
        mlog("mask vdi composer", r1);
        mlog("mask vdi buffer", r2);
        status_log("mask_vdi_composer", r1);
        status_log("mask_vdi_buffer", r2);
    }'''
s = s.replace(anchor, add, 1)
p.write_text(s)
print("v85 written")
PY
grep -n 'mask vdi composer' "$H/h7_preinit_v85.c" | head

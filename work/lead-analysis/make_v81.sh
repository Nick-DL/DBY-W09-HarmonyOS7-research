#!/bin/bash
# v81 = v79 + install /system/lib64/librender_trace.so into the overlay and run
# render_service with LD_PRELOAD=/system/lib64/librender_trace.so (syscall tracer).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v79.c" "$H/h7_preinit_v81.c"
python3 - "$H/h7_preinit_v81.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) install trace .so next to the other stubs (pre-overlay block)
anchor = '''        mlog("bootdetector stub bytes", copy_file("/stub_bootdetector.so",
              "/mnt/ovl/upper/system/lib64/init/libinit_bootDetector.z.so"));'''
assert anchor in s
s = s.replace(anchor, anchor + '''
        mlog("trace stub bytes", copy_file("/librender_trace.so",
              "/mnt/ovl/upper/system/lib64/librender_trace.so"));''', 1)

# 2) render child env: add LD_PRELOAD for render only (si == 1)
old = '''                char *ev[4];
                ev[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
                ev[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
                ev[2] = (char *)"HOME=/";
                ev[3] = 0;
                if (si == 1) {'''
assert old in s
new = '''                char *ev[5];
                ev[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
                ev[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
                ev[2] = (char *)"HOME=/";
                ev[4] = 0;
                if (si == 1) {
                    ev[3] = (char *)"LD_PRELOAD=/system/lib64/librender_trace.so";
                } else {
                    ev[3] = (char *)"LD_PRELOAD=";
                }
                if (si == 1) {'''
assert old in s
s = s.replace(old, new, 1)
p.write_text(s)
print("v81 written")
PY
grep -n 'librender_trace\|LD_PRELOAD=/system/lib64/librender_trace' "$H/h7_preinit_v81.c" | head

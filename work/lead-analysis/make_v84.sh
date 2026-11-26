#!/bin/bash
# v84 = v83 + mask H7 Maleoon (hvgr) GPU driver with a 0-byte bind mount and run
# render_service with H7 Mesa swrast/softpipe software fallback env.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v83.c" "$H/h7_preinit_v84.c"
python3 - "$H/h7_preinit_v84.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) mask libmaleoon_v300.so after the vendor mount
anchor = '    mlog("mount vendor", mount_retry("/dev/loop1", "/usr/vendor", "erofs", MS_RDONLY, 0, "mount vendor"));'
assert anchor in s
mask = anchor + '''
    /* H7 GPU driver is Huawei Maleoon (libhvgr); DBY has no /dev/hvgr0.
     * Mask it with an empty file so H7 libEGL falls back to Mesa (swrast). */
    {
        i64 mv = sys6(SYS_mount, (i64)"/empty",
                      (i64)"/usr/vendor/lib64/passthrough/libmaleoon_v300.so",
                      0, 4096 /*MS_BIND*/, 0, 0);
        mlog("mask maleoon", mv);
        status_log("mask_maleoon", mv);
    }'''
s = s.replace(anchor, mask, 1)

# 2) env block: Mesa software fallback + trace for render
old = '''                char *ev[5];
                ev[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
                ev[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
                ev[2] = (char *)"HOME=/";
                ev[4] = 0;
                ev[3] = (char *)"LD_PRELOAD=/system/lib64/librender_trace.so";'''
assert old in s
new = '''                char *ev[12];
                ev[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
                ev[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
                ev[2] = (char *)"HOME=/";
                ev[3] = (char *)"LD_PRELOAD=/system/lib64/librender_trace.so";
                if (si == 1) {
                    ev[4] = (char *)"MESA_LOADER_DRIVER_OVERRIDE=swrast";
                    ev[5] = (char *)"GALLIUM_DRIVER=softpipe";
                    ev[6] = (char *)"MESA_DEBUG=1";
                    ev[7] = (char *)"MESA_SHADER_CACHE_DIR=/cache/h7-bringup/mesa-cache";
                    ev[8] = (char *)"MESA_LOG_FILE=/cache/h7-bringup/mesa.log";
                    ev[9] = (char *)"LIBGL_DEBUG=verbose";
                    ev[10] = 0;
                    ev[11] = 0;
                } else {
                    ev[4] = 0;
                }'''
s = s.replace(old, new, 1)
p.write_text(s)
print("v84 written")
PY
grep -n 'mask maleoon\|MESA_LOADER_DRIVER_OVERRIDE' "$H/h7_preinit_v84.c" | head

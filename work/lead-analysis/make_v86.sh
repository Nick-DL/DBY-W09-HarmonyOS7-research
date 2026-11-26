#!/bin/bash
# v86 = v85 + h7-abi-auditor's librtrace.so (/rdtrace.so) injected into render_service
# via LD_PRELOAD + RTRACE_* env (their probe was validated under qemu with real render).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v85.c" "$H/h7_preinit_v86.c"
python3 - "$H/h7_preinit_v86.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) copy trace probe into chroot as /rdtrace.so (after mounts, before exec init)
anchor = '    mlog("mount ulog", mount_retry("/dev/sda10", "/usr/log", "ext4", 0, 0, "mount ulog"));'
assert anchor in s
s = s.replace(anchor, anchor + '''
    mlog("rdtrace bytes", copy_file("/rdtrace.so", "/usr/rdtrace.so"));''', 1)

# 2) render env: use /rdtrace.so with RTRACE_TARGET; keep Mesa vars
old = '''                char *ev[12];
                ev[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
                ev[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
                ev[2] = (char *)"HOME=/";
                ev[3] = (char *)"LD_PRELOAD=/system/lib64/librender_trace.so";'''
assert old in s
new = '''                char *ev[12];
                ev[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
                ev[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
                ev[2] = (char *)"HOME=/";
                ev[3] = (char *)"LD_PRELOAD=/rdtrace.so";'''
s = s.replace(old, new, 1)

# 3) add RTRACE env for render branch (replace terminator layout)
old2 = '''                    ev[9] = (char *)"LIBGL_DEBUG=verbose";
                    ev[10] = 0;
                    ev[11] = 0;'''
assert old2 in s
new2 = '''                    ev[9] = (char *)"LIBGL_DEBUG=verbose";
                    ev[10] = (char *)"RTRACE_TARGET=render_service";
                    ev[11] = 0;'''
s = s.replace(old2, new2, 1)
p.write_text(s)
print("v86 written")
PY
grep -n 'rdtrace\|RTRACE_TARGET' "$H/h7_preinit_v86.c" | head

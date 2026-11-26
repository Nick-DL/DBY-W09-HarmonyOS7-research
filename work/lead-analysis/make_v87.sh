#!/bin/bash
# v87 = v75 (clean-ish: no root service runner) with the legacy "direct samgr probe"
# child repurposed as a SINGLE render_service launcher carrying the auditor syscall
# probe (LD_PRELOAD=/rdtrace.so + RTRACE_TARGET) and kmsg phase markers.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v75.c" "$H/h7_preinit_v87.c"
python3 - "$H/h7_preinit_v87.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) install /rdtrace.so into chroot after mounts
anchor = '    mlog("mount ulog", mount_retry("/dev/sda10", "/usr/log", "ext4", 0, 0, "mount ulog"));'
assert anchor in s
s = s.replace(anchor, anchor + '''
    mlog("rdtrace bytes", copy_file("/rdtrace.so", "/usr/rdtrace.so"));''', 1)

# 2) retarget the direct-samgr probe child to render + trace + markers
start_marker = '    /* direct samgr probe: late exec after H7 init has set up /dev & sockets */'
i = s.index(start_marker)
# find end of that block: next top-level comment '/* status sampler'
j = s.index('    /* status sampler', i)
block = s[i:j]
# delay 18000 -> 20000
block = block.replace('while (slept < 18000)', 'while (slept < 20000)')
# exec path + env
old_exec = '''            char *av[2];
            av[0] = (char *)"/system/bin/samgr";
            av[1] = 0;
            char *ev[4];
            ev[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
            ev[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
            ev[2] = (char *)"HOME=/";
            ev[3] = 0;
            sys3(SYS_execve, (i64)av[0], (i64)av, (i64)ev);'''
assert old_exec in block, "direct probe exec block not found"
new_exec = '''            char *av[2];
            av[0] = (char *)"/system/bin/render_service";
            av[1] = 0;
            char *ev[8];
            ev[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
            ev[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
            ev[2] = (char *)"HOME=/";
            ev[3] = (char *)"LD_PRELOAD=/rdtrace.so";
            ev[4] = (char *)"RTRACE_TARGET=render_service";
            ev[5] = (char *)"RTRACE_FSYNC_MS=200";
            ev[6] = (char *)"RTRACE_LOG=/cache/h7-bringup/render-syscall.log";
            ev[7] = 0;
            {
                int mf = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", O_WRONLY, 0, 0, 0, 0);
                if (mf >= 0) {
                    const char *mk = "R87-EXEC-RENDER execve now\\n";
                    int ml = 0; while (mk[ml]) ml++;
                    sys3(SYS_write, mf, (i64)mk, ml);
                    sys1(SYS_close, mf);
                }
            }
            sys3(SYS_execve, (i64)av[0], (i64)av, (i64)ev);'''
block = block.replace(old_exec, new_exec, 1)
# rename tags/comments
block = block.replace('direct samgr probe', 'single render probe')
s = s[:i] + block + s[j:]
p.write_text(s)
print("v87 written")
PY
grep -n 'R87-EXEC-RENDER\|single render probe\|rdtrace bytes' "$H/h7_preinit_v87.c" | head

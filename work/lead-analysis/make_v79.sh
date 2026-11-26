#!/bin/bash
# v79 = v78 + render_service runs as uid 1003 / gids of its real cfg (instead of root);
# service table: samgr(root) + render_service(uid 1003). Sampler unchanged.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v78.c" "$H/h7_preinit_v79.c"
python3 - "$H/h7_preinit_v79.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# insert uid/gid drop for render (si == 1) right before exec
old = '''                char *ev[4];
                ev[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
                ev[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
                ev[2] = (char *)"HOME=/";
                ev[3] = 0;
                sys3(SYS_execve, (i64)svc_paths[si], (i64)svc_argv[si], (i64)ev);'''
new = '''                char *ev[4];
                ev[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
                ev[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
                ev[2] = (char *)"HOME=/";
                ev[3] = 0;
                if (si == 1) {
                    /* render_service: uid graphics(1003), gids from donor cfg */
                    i64 gids[5];
                    gids[0] = 1000; gids[1] = 5000; gids[2] = 1065; gids[3] = 3070; gids[4] = 3036;
                    sys3(159 /*setgroups*/, 5, (i64)gids, 0);
                    sys1(144 /*setgid*/, 1000);
                    sys1(146 /*setuid*/, 1003);
                }
                sys3(SYS_execve, (i64)svc_paths[si], (i64)svc_argv[si], (i64)ev);'''
assert old in s
s = s.replace(old, new, 1)
p.write_text(s)
print("v79 written")
PY
grep -n 'setgroups\|setuid(1003)' "$H/h7_preinit_v79.c" | head

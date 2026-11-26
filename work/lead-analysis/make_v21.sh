#!/bin/bash
set -eu
BI=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image
cp "$BI/h7/h7_preinit_v15.c" "$BI/h7/h7_preinit_v21.c"
python3 - <<'PY'
import pathlib
p = pathlib.Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/h7_preinit_v21.c')
s = p.read_text()
# 1) switch LD_PRELOAD helper to the trace helper
s = s.replace('/kick_helper.so', '/trace_helper.so')
s = s.replace('LD_PRELOAD=/system/lib64/kick_helper.so', 'LD_PRELOAD=/system/lib64/trace_helper.so')
s = s.replace('kick helper src fd', 'trace helper src fd').replace('kick helper dst fd', 'trace helper dst fd').replace('kick helper bytes', 'trace helper bytes')
# 2) bind-mount the recovery cache into the new root after the /usr overlay is ready
anchor = '    logboth("H7DS: /usr ready\\n");'
ins = '''    logboth("H7DS: /usr ready\\n");

    /* bind the recovery cache into the new root: the LD_PRELOAD tracer writes
     * /cache/h7hook.log there so we can read it after the reset. */
    {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/cache", 0755);
        i64 cb = sys6(SYS_mount, (i64)"/mnt/cache", (i64)"/usr/cache", 0, 4096 /*MS_BIND*/, 0, 0);
        mlog("bind usr cache", cb);
    }'''
assert anchor in s
s = s.replace(anchor, ins, 1)
p.write_text(s)
print("v21 written")
PY
grep -n 'trace_helper\|bind usr cache' "$BI/h7/h7_preinit_v21.c" | head

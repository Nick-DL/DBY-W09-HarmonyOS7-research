#!/bin/bash
# Patch h7lab: explicitly seed the 5 bootfail/stub files (recursive walk missed them).
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()
anchor = '        char lb[80]; char nb[24]; u2s(nb, (u64)scnt);\n        scopy(lb, "seeded upper files="); scat(lb, nb);\n        bootlog(lb);'
assert anchor in s
new = anchor + r'''
        /* explicit stubs (deterministic; the recursive walk has been flaky for these) */
        {
            const char *rel[5] = {
                "/system/lib64/init/libinit_bootDetector.z.so",
                "/system/lib64/kick_pid1.so",
                "/system/lib64/libload_policy.z.so",
                "/system/lib64/reboot_trap.so",
                "/system/lib64/trace_lite.so"
            };
            i64 extra = 0;
            for (int i = 0; i < 5; i++) {
                char sp[320], dp[320];
                path_join(sp, LAB "/upper-seed", rel[i]);
                path_join(dp, LAB "/ovl/upper", rel[i]);
                mkdir_p(dp);
                if (copy_file(sp, dp) > 0) extra++;
            }
            char lb2[80]; char nb2[16]; u2s(nb2, (u64)extra);
            scopy(lb2, "seeded stubs="); scat(lb2, nb2); bootlog(lb2);
        }'''
s = s.replace(anchor, new, 1)
p.write_text(s)
print('patched12')
PY
bash build.sh 2>&1 | tail -4

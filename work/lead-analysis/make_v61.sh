#!/bin/bash
# v61: v60 + inject a custom init cfg that lets us drive "start samgr" through
# the param trigger mechanism, so we can see the real ServiceStart failure reason.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v60.c" "$H/h7_preinit_v61.c"
python3 - "$H/h7_preinit_v61.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# write the custom cfg right before the overlay mount (raw upper dir is fine pre-mount)
anchor = '    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr", 0755);\n    i64 r = mount_retry("overlay", "/usr", "overlay", 0,'
assert anchor in s
inject = '''    /* custom init cfg: trigger "start samgr" via a param condition */
    {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system", 0755);
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/etc", 0755);
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/etc/init", 0755);
        int cf = open_wr("/mnt/ovl/upper/system/etc/init/h7bringup.cfg");
        if (cf >= 0) {
            const char *cfg =
                "{\\n"
                "  \\"jobs\\" : [{\\n"
                "    \\"name\\" : \\"param:h7.start.samgr=*\\",\\n"
                "    \\"condition\\" : \\"h7.start.samgr=*\\",\\n"
                "    \\"cmds\\" : [ \\"start samgr\\", \\"start hdf_devmgr\\" ]\\n"
                "  }],\\n"
                "  \\"services\\" : []\\n"
                "}\\n";
            sys3(SYS_write, cf, (i64)cfg, slen(cfg));
            sys1(SYS_fsync, cf);
            sys1(SYS_close, cf);
            mlog("custom h7bringup.cfg written", 1);
        }
    }
''' + anchor
s = s.replace(anchor, inject, 1)

# param helper to flip the custom trigger at ~26s
old = '            run_h7_tool("/system/bin/param", av, 30000, "/mnt/cache/h7-bringup/param-completed.log");'
assert old in s
new = old + '''
            /* second helper reuses the same child? no: spawn separately below */
            ;
        }
        mlog("param helper 2 pid", pid);
    }
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            char *av[5];
            av[0] = (char *)"/system/bin/param";
            av[1] = (char *)"set";
            av[2] = (char *)"h7.start.samgr";
            av[3] = (char *)"1";
            av[4] = 0;
            run_h7_tool("/system/bin/param", av, 26000, "/mnt/cache/h7-bringup/param-samgr.log");
            sys1(SYS_exit, 0);
        }
        mlog("param helper 3 pid", pid);
    }
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            /* dummy block to keep braces balanced */
            sys1(SYS_exit, 0);
        }
    }
    if (0) {
        i64 pid = 0;
        {
            char *av[5];
            av[0] = 0; av[1] = 0; av[2] = 0; av[3] = 0; av[4] = 0;
            run_h7_tool("/system/bin/param", av, 30000, "/mnt/cache/h7-bringup/param-completed.log");'''
s = s.replace(old, new, 1)
p.write_text(s)
print("v61 written")
PY
grep -n 'custom h7bringup\|param helper 3\|h7.start.samgr' "$H/h7_preinit_v61.c" | head

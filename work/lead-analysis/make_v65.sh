#!/bin/bash
# v65: v64 +
#  1) unlink /dev/kmsg right before H7 init exec (restores init's own kmsg logging;
#     audit found pre-created /dev/kmsg EEXIST made init skip OpenLogDevice)
#  2) bind /cache -> /mnt/cache so h7probe/probes can write /cache/h7-bringup/
#  3) split custom cfg into separate files: zz-job.cfg (jobs only) +
#     zz-svc-a.cfg (h7t_a path=/system/bin/param) + zz-svc-b.cfg (h7t_b path=/system/bin/samgr)
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v64.c" "$H/h7_preinit_v65.c"
python3 - "$H/h7_preinit_v65.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# --- 3) replace the single custom cfg with three separate cfg files
start = s.index('            const char *cfg =')
end = s.index('            sys3(SYS_write, cf, (i64)cfg, slen(cfg));')
newcfg = '''            const char *cfg =
                "{\\n"
                "  \\"jobs\\" : [{\\n"
                "    \\"name\\" : \\"param:h7.a=*\\",\\n"
                "    \\"condition\\" : \\"h7.a=*\\",\\n"
                "    \\"cmds\\" : [ \\"start h7t_a\\" ]\\n"
                "  }, {\\n"
                "    \\"name\\" : \\"param:h7.b=*\\",\\n"
                "    \\"condition\\" : \\"h7.b=*\\",\\n"
                "    \\"cmds\\" : [ \\"start h7t_b\\" ]\\n"
                "  }, {\\n"
                "    \\"name\\" : \\"param:h7.samgr=*\\",\\n"
                "    \\"condition\\" : \\"h7.samgr=*\\",\\n"
                "    \\"cmds\\" : [ \\"start samgr\\" ]\\n"
                "  }],\\n"
                "  \\"services\\" : []\\n"
                "}\\n";
'''
s = s[:start] + newcfg + s[end:]

# after writing zz-job.cfg (the cfg above), also write the two service cfgs
anchor = '''            sys3(SYS_write, cf, (i64)cfg, slen(cfg));
            sys1(SYS_fsync, cf);
            sys1(SYS_close, cf);
            mlog("custom h7bringup.cfg written", 1);'''
assert anchor in s
extra = anchor + '''
            {
                const char *svc_a =
                    "{\\n"
                    "  \\"services\\" : [{\\n"
                    "    \\"name\\" : \\"h7t_a\\",\\n"
                    "    \\"path\\" : [ \\"/system/bin/param\\" ],\\n"
                    "    \\"uid\\" : \\"root\\",\\n"
                    "    \\"gid\\" : [ \\"root\\" ],\\n"
                    "    \\"start-mode\\" : \\"condition\\"\\n"
                    "  }]\\n"
                    "}\\n";
                const char *svc_b =
                    "{\\n"
                    "  \\"services\\" : [{\\n"
                    "    \\"name\\" : \\"h7t_b\\",\\n"
                    "    \\"path\\" : [ \\"/system/bin/samgr\\" ],\\n"
                    "    \\"uid\\" : \\"samgr\\",\\n"
                    "    \\"gid\\" : [ \\"samgr\\", \\"system\\", \\"readproc\\", \\"data_reserve\\" ],\\n"
                    "    \\"start-mode\\" : \\"condition\\"\\n"
                    "  }]\\n"
                    "}\\n";
                int fa = open_wr("/mnt/ovl/upper/system/etc/init/zz-svc-a.cfg");
                if (fa >= 0) { sys3(SYS_write, fa, (i64)svc_a, slen(svc_a)); sys1(SYS_fsync, fa); sys1(SYS_close, fa); }
                int fb = open_wr("/mnt/ovl/upper/system/etc/init/zz-svc-b.cfg");
                if (fb >= 0) { sys3(SYS_write, fb, (i64)svc_b, slen(svc_b)); sys1(SYS_fsync, fb); sys1(SYS_close, fb); }
                mlog("zz svc cfgs", fa * 1000 + fb);
            }'''
s = s.replace(anchor, extra, 1)

# --- 2) bind /cache -> /mnt/cache (after cache mount)
anchor2 = '    mlog("mount cache", mount_retry("/dev/sda10", "/mnt/cache", "ext4", 0, 0, "mount cache"));'
assert anchor2 in s
s = s.replace(anchor2, anchor2 + '''
    {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/cache", 0755);
        i64 cb = sys6(SYS_mount, (i64)"/mnt/cache", (i64)"/cache", 0, 4096 /*MS_BIND*/, 0, 0);
        mlog("bind /cache", cb);
    }''', 1)

# --- 1) unlink /dev/kmsg right before the final exec of /bin/init
anchor3 = '    sys3(SYS_execve, (i64)"/bin/init", (i64)argv, (i64)envp);'
assert anchor3 in s
s = s.replace(anchor3, '''    sys1(SYS_unlink, (i64)"/dev/kmsg");   /* let H7 init create its own kmsg node (restore logging) */
''' + anchor3, 1)
p.write_text(s)
print("v65 written")
PY
grep -n 'zz svc cfgs\|bind /cache\|SYS_unlink' "$H/h7_preinit_v65.c" | head

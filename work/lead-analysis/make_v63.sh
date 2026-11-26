#!/bin/bash
# v63: v62 + aligned custom cfg (two test services: full samgr clone + minimal)
#      + preinit status checks for paths that can cause SERVICE_ATTR_INVALID.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v62.c" "$H/h7_preinit_v63.c"
python3 - "$H/h7_preinit_v63.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

start = s.index('            const char *cfg =')
end = s.index('            sys3(SYS_write, cf, (i64)cfg, slen(cfg));')
newcfg = '''            const char *cfg =
                "{\\n"
                "  \\"jobs\\" : [{\\n"
                "    \\"name\\" : \\"param:h7.start.test=*\\",\\n"
                "    \\"condition\\" : \\"h7.start.test=*\\",\\n"
                "    \\"cmds\\" : [ \\"start h7test\\", \\"start h7test2\\" ]\\n"
                "  }],\\n"
                "  \\"services\\" : [{\\n"
                "    \\"name\\" : \\"h7test\\",\\n"
                "    \\"path\\" : [ \\"/system/bin/samgr\\" ],\\n"
                "    \\"critical\\" : [1, 1, 60],\\n"
                "    \\"importance\\" : -20,\\n"
                "    \\"uid\\" : \\"samgr\\",\\n"
                "    \\"gid\\" : [ \\"samgr\\", \\"system\\", \\"readproc\\", \\"data_reserve\\" ],\\n"
                "    \\"writepid\\" : [ \\"/dev/memcg/perf_sensitive/cgroup.procs\\" ],\\n"
                "    \\"file\\" : [ \\"/dev/kmsg rd 0660 root system\\" ],\\n"
                "    \\"bootevents\\" : \\"bootevent.h7test.ready\\",\\n"
                "    \\"secon\\" : \\"u:r:samgr:s0\\",\\n"
                "    \\"start-mode\\" : \\"boot\\"\\n"
                "  }, {\\n"
                "    \\"name\\" : \\"h7test2\\",\\n"
                "    \\"path\\" : [ \\"/system/bin/samgr\\" ],\\n"
                "    \\"uid\\" : \\"root\\",\\n"
                "    \\"gid\\" : [ \\"root\\" ],\\n"
                "    \\"start-mode\\" : \\"boot\\"\\n"
                "  }]\\n"
                "}\\n";
'''
s = s[:start] + newcfg + s[end:]

# preinit status checks for likely-invalid causes
anchor = '    neutralise_cfg("boot_detector.cfg");'
checks = '''    /* record presence of paths implicated in SERVICE_ATTR_INVALID */
    {
        struct { const char *p; } chk[] = {
            {"/mnt/sysro/system/bin/samgr"},
            {"/mnt/sysro/system/etc/sandbox/system-sandbox.json"},
            {"/mnt/sysro/system/etc/sandbox/chipset-sandbox.json"},
            {"/mnt/sysro/system/etc/seccomp"},
            {"/mnt/sysro/system/etc/group"},
            {"/mnt/sysro/system/etc/passwd"},
            {0}
        };
        for (int i = 0; chk[i].p; i++) {
            char st[64]; int n = 0;
            const char *q = chk[i].p;
            while (*q && n < 60) st[n++] = *q++;
            st[n] = 0;
            i64 r = stat_path(chk[i].p);
            mlog(st, r);
            status_log("stat", r);
        }
    }
''' + anchor
s = s.replace(anchor, checks, 1)
p.write_text(s)
print("v63 written")
PY
grep -n 'h7test2\|stat_path' "$H/h7_preinit_v63.c" | head

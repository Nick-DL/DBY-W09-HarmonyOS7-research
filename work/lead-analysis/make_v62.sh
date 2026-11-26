#!/bin/bash
# v62: v61 + inject a *test service* of our own (path=/system/bin/samgr, uid root)
# to check whether service definitions parse/start at all in this environment.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v61.c" "$H/h7_preinit_v62.c"
python3 - "$H/h7_preinit_v62.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# replace custom cfg body with jobs + a test service
old = '''            const char *cfg =
                "{\\n"
                "  \\"jobs\\" : [{\\n"
                "    \\"name\\" : \\"param:h7.start.samgr=*\\",\\n"
                "    \\"condition\\" : \\"h7.start.samgr=*\\",\\n"
                "    \\"cmds\\" : [ \\"start samgr\\", \\"start hdf_devmgr\\" ]\\n"
                "  }],\\n"
                "  \\"services\\" : []\\n"
                "}\\n";'''
assert old in s
new = '''            const char *cfg =
                "{\\n"
                "  \\"jobs\\" : [{\\n"
                "    \\"name\\" : \\"param:h7.start.test=*\\",\\n"
                "    \\"condition\\" : \\"h7.start.test=*\\",\\n"
                "    \\"cmds\\" : [ \\"start h7test\\" ]\\n"
                "  }, {\\n"
                "    \\"name\\" : \\"param:h7.start.samgr=*\\",\\n"
                "    \\"condition\\" : \\"h7.start.samgr=*\\",\\n"
                "    \\"cmds\\" : [ \\"start samgr\\" ]\\n"
                "  }],\\n"
                "  \\"services\\" : [{\\n"
                "    \\"name\\" : \\"h7test\\",\\n"
                "    \\"path\\" : [ \\"/system/bin/samgr\\" ],\\n"
                "    \\"uid\\" : \\"root\\",\\n"
                "    \\"gid\\" : [ \\"root\\" ],\\n"
                "    \\"start-mode\\" : \\"condition\\"\\n"
                "  }]\\n"
                "}\\n";'''
s = s.replace(old, new, 1)

# helper: set h7.start.test early (24s) instead of 26s samgr
old2 = '''            av[2] = (char *)"h7.start.samgr";
            av[3] = (char *)"1";
            av[4] = 0;
            run_h7_tool("/system/bin/param", av, 26000, "/mnt/cache/h7-bringup/param-samgr.log");'''
assert old2 in s
new2 = '''            av[2] = (char *)"h7.start.test";
            av[3] = (char *)"1";
            av[4] = 0;
            run_h7_tool("/system/bin/param", av, 24000, "/mnt/cache/h7-bringup/param-test.log");'''
s = s.replace(old2, new2, 1)
p.write_text(s)
print("v62 written")
PY
grep -n 'h7test\|h7.start.test' "$H/h7_preinit_v62.c" | head

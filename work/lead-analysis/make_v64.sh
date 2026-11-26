#!/bin/bash
# v64: v63 + do NOT stub libinit_bootDetector.z.so / libtimer_init.z.so
#       (hypothesis: H7's bootfail/critical-service plugins are needed for
#        service parsing; stubbing them makes services SERVICE_ATTR_INVALID).
#       cfg simplified back to jobs-only (known to parse).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v63.c" "$H/h7_preinit_v64.c"
python3 - "$H/h7_preinit_v64.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) drop the libtimer_init stub copy
old = '''        mlog("stub timer bytes", copy_file("/stub_bootdetector.so",
              "/mnt/ovl/upper/system/lib64/init/autorun/libtimer_init.z.so"));
'''
assert old in s
s = s.replace(old, '', 1)

# 2) drop the libinit_bootDetector stub install block
start_marker = '        int sf = open_rd("/stub_bootdetector.so");'
end_marker = '        int kf = open_rd("/trace_lite.so");'
i = s.index(start_marker)
j = s.index(end_marker)
s = s[:i] + s[j:]

# 3) cfg: jobs-only again (services array empty)
start = s.index('            const char *cfg =')
end = s.index('            sys3(SYS_write, cf, (i64)cfg, slen(cfg));')
newcfg = '''            const char *cfg =
                "{\\n"
                "  \\"jobs\\" : [{\\n"
                "    \\"name\\" : \\"param:h7.start.samgr=*\\",\\n"
                "    \\"condition\\" : \\"h7.start.samgr=*\\",\\n"
                "    \\"cmds\\" : [ \\"start samgr\\", \\"start hdf_devmgr\\" ]\\n"
                "  }],\\n"
                "  \\"services\\" : []\\n"
                "}\\n";
'''
s = s[:start] + newcfg + s[end:]
p.write_text(s)
print("v64 written")
PY
grep -n 'stub timer\|libinit_bootDetector\|h7.start.samgr' "$H/h7_preinit_v64.c" | head

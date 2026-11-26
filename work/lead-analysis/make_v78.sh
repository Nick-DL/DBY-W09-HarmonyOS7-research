#!/bin/bash
# v78 = v76 + second root service replaced by render_service (to test whether it is
# the ~42s reset trigger), sampler matches samgr + render_service.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v76.c" "$H/h7_preinit_v78.c"
python3 - "$H/h7_preinit_v78.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) second service: hdf_devmgr -> render_service
s = s.replace('svc_paths[1] = "/system/bin/hdf_devmgr"; svc_delays[1] = 23000; svc_tags[1] = "root-hdf";',
              'svc_paths[1] = "/system/bin/render_service"; svc_delays[1] = 24000; svc_tags[1] = "root-render";')
s = s.replace('open_wr(si == 0 ? "/mnt/cache/h7-bringup/root-samgr.log"\n                                        : "/mnt/cache/h7-bringup/root-hdf.log");',
              'open_wr(si == 0 ? "/mnt/cache/h7-bringup/root-samgr.log"\n                                        : "/mnt/cache/h7-bringup/root-render.log");')

# 2) sampler: detect render_service instead of hdf_devmgr
old_match = '''                                    if (cn >= 10 && cbuf[0]=='h'&&cbuf[1]=='d'&&cbuf[2]=='f'&&cbuf[3]=='_'&&cbuf[4]=='d'&&cbuf[5]=='e'&&cbuf[6]=='v'&&cbuf[7]=='m'&&cbuf[8]=='g'&&cbuf[9]=='r') is_hdf = 1;'''
new_match = '''                                    if (cn >= 14 && cbuf[0]=='r'&&cbuf[1]=='e'&&cbuf[2]=='n'&&cbuf[3]=='d'&&cbuf[4]=='e'&&cbuf[5]=='r'&&cbuf[6]=='_'&&cbuf[7]=='s'&&cbuf[8]=='e'&&cbuf[9]=='r'&&cbuf[10]=='v'&&cbuf[11]=='i'&&cbuf[12]=='c'&&cbuf[13]=='e') is_hdf = 1;'''
assert old_match in s
s = s.replace(old_match, new_match, 1)
s = s.replace('const char *h3 = " hdf=";', 'const char *h3 = " render=";')
s = s.replace('const char *h5 = " binder_hdf=";', 'const char *h5 = " binder_render=";')
p.write_text(s)
print("v78 written")
PY
grep -n 'root-render\|render=' "$H/h7_preinit_v78.c" | head

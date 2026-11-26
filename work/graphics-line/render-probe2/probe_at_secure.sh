#!/bin/bash
# probe A: AT_SECURE / file caps / setuid evidence for H7 render_service
set -u
S=/var/tmp/w10sys/system
echo "=== permissions of render-related binaries (setuid/setgid bits) ==="
for f in render_service sa_main samgr foundation composer_host hdf_devmgr; do
  ls -la "$S/bin/$f" 2>/dev/null || true
done
echo
echo "=== find setuid/setgid files in donor system/bin and lib64 (first 30) ==="
find "$S/bin" "$S/lib64" -maxdepth 2 -perm /6000 -type f 2>/dev/null | head -30
echo
echo "=== xattr via python (security.capability / security.selinux / all) ==="
python3 - "$S" <<'PY'
import os, sys
S = sys.argv[1]
files = [
    S+"/bin/render_service", S+"/bin/sa_main", S+"/bin/samgr",
    S+"/system/bin/render_service" if False else S+"/bin/render_service",
]
seen=set()
for f in files:
    if f in seen or not os.path.exists(f): continue
    seen.add(f)
    print("--", f)
    try:
        print("   xattrs:", os.listxattr(f, follow_symlinks=False))
        for a in os.listxattr(f, follow_symlinks=False):
            try:
                v = os.getxattr(f, a, follow_symlinks=False)
                print("   ", a, "=", v.hex(), repr(v[:64]))
            except Exception as e:
                print("   ", a, "getxattr fail:", e)
    except Exception as e:
        print("   listxattr fail:", e)
PY
echo
echo "=== H7 init binary: capability-related strings/symbols ==="
INIT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf/system/bin/init
strings -a -n 5 "$INIT" | grep -iE 'capability|security.cap|setcap|filecap|ambient|PR_CAP|_caps|SYS_NICE|capset' | head -30
echo
echo "=== graphic.cfg caps field ==="
sed -n '/"name" : "render_service"/,/}/p' "$S/etc/init/graphic.cfg" | head -40
echo
echo "=== other cfg caps examples (samgr/sa_main services) ==="
grep -rh '"caps"' "$S/etc/init" 2>/dev/null | sort | uniq -c | sort -rn | head -20

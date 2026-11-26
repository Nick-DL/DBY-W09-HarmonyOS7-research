#!/bin/bash
set -u
S=/var/tmp/w10sys
echo "=== passwd entries for service users ==="
for u in root system samgr batterycare_service hdf_devmgr foundation readproc data_reserve watchdog_service; do
  line=$(grep -E "^${u}:" "$S/system/etc/passwd")
  echo "$u -> ${line:-MISSING}"
done
echo
echo "=== group entries ==="
for g in root system samgr batterycare_service hdf_devmgr readproc data_reserve; do
  line=$(grep -E "^${g}:" "$S/system/etc/group")
  echo "$g -> ${line:-MISSING}"
done
echo
echo "=== const.sandbox / sandbox param files ==="
grep -rn 'const.sandbox' "$S/system/etc/param" 2>/dev/null | head -5
echo
echo "=== cfgs with sandbox field, value histogram ==="
grep -h '"sandbox"' "$S/system/etc/init"/*.cfg | sed 's/[[:space:]]//g' | sort | uniq -c | sort -rn | head
echo
echo "=== hdf_devmgr cfg (full) ==="
cat "$S/system/etc/init/hdf_devmgr.cfg"
echo
echo "=== hwnffserver.cfg service block ==="
sed -n '/"services"/,$p' "$S/system/etc/init/hwnffserver.cfg" | head -40
echo
echo "=== does /system/bin/hwnffserver exist? ==="
ls -la "$S/system/bin/hwnffserver" 2>&1
echo "=== sa_main etc exist ==="
ls -la "$S/system/bin/sa_main" "$S/system/bin/samgr" 2>&1
echo
echo "=== largest cfg sizes (top 10) ==="
ls -laS "$S/system/etc/init" | head -12

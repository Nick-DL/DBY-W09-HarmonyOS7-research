#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
INIT=$D/work/userspace-audit/elf/system/bin/init
echo "=== /var/tmp/w10sys top-level ==="
ls -la /var/tmp/w10sys | head -35
echo
echo "=== samgr_standard.cfg (full) ==="
cat /var/tmp/w10sys/system/etc/init/samgr_standard.cfg
echo
echo "=== passwd/group entries ==="
grep -E '^(samgr|root|system|foundation|hdf_devmgr|batterycare_service|hwnffearly)[:]' /var/tmp/w10sys/system/etc/passwd
grep -E '^(samgr|root|system|foundation|hdf_devmgr|batterycare_service|hwnffearly)[:]' /var/tmp/w10sys/system/etc/group
echo
echo "=== profile files matching samgr ==="
ls /var/tmp/w10sys/system/profile/ 2>/dev/null | grep -iE 'samgr|foundation' | head
echo
echo "=== init binary strings: invalid/passwd/group/uid/sandbox/seccomp/pathArgs ==="
strings -a -t x -n 5 "$INIT" | grep -iE 'invalid|pathArgs|passwd|group|uid|gid|sandbox|seccomp|attr' | head -120
echo
echo "=== reference source: SERVICE_ATTR_INVALID / uid lookup ==="
R=$D/work/openharmony-init-reference
grep -rn 'SERVICE_ATTR_INVALID\|GetUserIdByName\|GetGroupIdByName\|getpwnam\|getgrnam\|pathArgs invalid' "$R" --include='*.c' --include='*.h' | head -40

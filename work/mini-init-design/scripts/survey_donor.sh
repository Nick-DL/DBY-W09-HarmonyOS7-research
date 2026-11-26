#!/bin/bash
# Offline survey of the H7 donor system for the mini-init feasibility study.
# Read-only. Run: wsl -d Ubuntu -u root -- bash /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/mini-init-design/scripts/survey_donor.sh
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/mini-init-design/scripts/donor-survey.txt
exec > "$OUT" 2>&1
SYS=/var/tmp/w10sys
VEN=/var/tmp/w10mnt-vendor
PROD=/var/tmp/w10mnt-sys_prod
CHIP=/var/tmp/w10mnt-chip_prod
echo "############ 1. profile dir ############"
ls -la $SYS/system/profile/ 2>/dev/null | head -60
echo
echo "############ 2. foundation.json (head 3000 bytes) ############"
head -c 3000 $SYS/system/profile/foundation.json 2>/dev/null
echo
echo "############ 3. profile files mentioning render/window/display ############"
grep -rl -E "render_service|window_manager|display_manager|composer" $SYS/system/profile/ 2>/dev/null | head -20
echo
echo "############ 4. cfg referencing render/window/wms ############"
grep -rn -E "render_service|window_manager|\"wms|display_manager|composer_service" \
  $SYS/system/etc/init/ $VEN/etc/init/ $PROD/etc/init/ $CHIP/etc/init/ 2>/dev/null | head -40
echo
echo "############ 5. system/bin names matching graphics/display ############"
ls $SYS/system/bin/ | grep -iE "render|window|composer|display|graphic|surface|vsync|drm|hdf" | head -60
echo
echo "############ 6. system/etc top-level dirs ############"
ls $SYS/system/etc/ | head -80
echo
echo "############ 7. system/lib64 init-related libs ############"
ls $SYS/system/lib64/ | grep -E "beget|systemparam|init|sandbox|selinux|access_token|hdf" | head -40
echo
echo "############ 8. param dirs ############"
echo "-- system/etc/param --"; ls $SYS/system/etc/param/ | head -40
echo "-- count: $(ls $SYS/system/etc/param/ 2>/dev/null | wc -l)"
echo "-- ohos_const --"; ls $SYS/system/etc/param/ohos_const/ 2>/dev/null
echo
echo "############ 9. bootevent param definitions ############"
grep -rn "bootevent" $SYS/system/etc/param/ 2>/dev/null | head -30
echo
echo "############ 10. group cfg files ############"
find $SYS/system/etc/init $VEN/etc/init $PROD/etc/init $CHIP/etc/init -maxdepth 1 -name "*.group.cfg" 2>/dev/null
echo
echo "############ 11. all jobs with condition= (trigger wiring) ############"
grep -rn -B2 -A6 '"condition"' $SYS/system/etc/init/*.cfg 2>/dev/null | head -200
echo
echo "############ 12. service socket definitions (name/family/type/paths) ############"
grep -rn -A10 '"socket"' $SYS/system/etc/init/*.cfg 2>/dev/null | grep -E '"name"|"family"|"type"|"permissions"|socket' | head -80
echo
echo "############ 13. /system/etc/init dir full listing (non-cfg) ############"
find $SYS/system/etc/init -maxdepth 1 -type f ! -name "*.cfg" 2>/dev/null | head -40
echo
echo "############ 14. sandbox json / seccomp policy presence ############"
ls $SYS/system/etc/sandbox 2>/dev/null | head -20
ls $SYS/system/etc/seccomp_policy 2>/dev/null | head -20
echo
echo "############ 15. ueventd config ############"
ls $SYS/system/etc/ueventd* 2>/dev/null; head -40 $SYS/system/etc/ueventd.config 2>/dev/null
echo
echo "############ 16. bin inventory: pid1-capable / init tools ############"
ls $SYS/system/bin/ | grep -iE "^init|beget|param|uevent|hdf|samgr|sa_main|appspawn|access_token|hilog|watchdog|reboot|kick" | head -60
echo
echo "############ 17. passwd/group for service uids ############"
grep -E "^(samgr|foundation|appspawn|hdf|logd|system|root|graphics|render|window|ueventd|paramwatcher|shell|access_token|ddms|data_reserve|readproc|update|installs|nwebspawn|sandbox_manager|restorecon)" $SYS/system/etc/passwd 2>/dev/null | head -60
echo "-- groups --"
grep -E "^(samgr|foundation|appspawn|hdf|logd|system|root|graphics|render|window|ueventd|readproc|data_reserve|shell|access_token|ddms)" $SYS/system/etc/group 2>/dev/null | head -60
echo
echo "############ DONE ############"

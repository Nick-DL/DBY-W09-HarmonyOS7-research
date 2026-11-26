#!/bin/bash
# third donor survey for mini-init design
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/mini-init-design/scripts/donor-survey3.txt
exec > "$OUT" 2>&1
SYS=/var/tmp/w10sys
VEN=/var/tmp/w10mnt-vendor
PROD=/var/tmp/w10mnt-sys_prod
CHIP=/var/tmp/w10mnt-chip_prod

echo "############ A. who defines composer_host / allocator_host / hdf_devhost ############"
grep -rln -E 'composer_host|allocator_host|hdf_devhost' $SYS/system/etc/init/ $VEN/etc/init/ $PROD/etc/init/ $CHIP/etc/init/ 2>/dev/null
for f in $(grep -rln -E 'composer_host|allocator_host|hdf_devhost' $SYS/system/etc/init/ $VEN/etc/init/ $PROD/etc/init/ $CHIP/etc/init/ 2>/dev/null); do
  echo "=== $f ==="; cat "$f"; echo
done

echo "############ B. sys_prod / chip_prod etc tree ############"
find $PROD -maxdepth 4 -type d 2>/dev/null | head -40
echo '--- files ---'
find $PROD -maxdepth 4 -type f 2>/dev/null | head -40
find $CHIP -maxdepth 4 -type d 2>/dev/null | head -20
find $CHIP -maxdepth 4 -type f 2>/dev/null | head -30

echo "############ C. all vendor/etc/init cfg contents of display/gpu/audio-critical ############"
for f in $VEN/etc/init/init.gpu.cfg $VEN/etc/init/lcdscreen.cfg $VEN/etc/init/displayengine.cfg $VEN/etc/init/touchscreen.cfg; do
  echo "=== $f ==="; cat "$f" 2>/dev/null | head -100; echo
done

echo "############ D. ld-musl namespace ini ############"
cat $SYS/system/etc/ld-musl-namespace-aarch64.ini 2>/dev/null

echo "############ E. init autorun plugin list ############"
ls -la $SYS/system/lib64/init/autorun/ 2>/dev/null
ls -la $SYS/system/lib64/init/reboot/ 2>/dev/null

echo "############ F. grep socket names used by init in libs ############"
for s in paramservice fd_holder init_control_fd hilogInput PropBridge CJAppSpawn AppSpawn; do
  echo "--- $s ---"
  grep -rl "$s" $SYS/system/lib64/full/*.z.so $SYS/system/lib64/chipset-sdk-sp/*.z.so 2>/dev/null | head -8
done

echo "############ G. begetctl service control strings ############"
grep -aoE 'begetctl|start_service|stop_service|setparam|getparam|param get|param set' $SYS/system/bin/begetctl 2>/dev/null | sort | uniq -c | head

echo "############ H. hidumper / aa / bm availability and needed libs ############"
ls -la $SYS/system/bin/hidumper $SYS/system/bin/aa $SYS/system/bin/bm $SYS/system/bin/hisysevent 2>/dev/null

echo "############ I. access_token init pieces ############"
ls -la $SYS/system/bin/access_token* $SYS/system/etc/access_token 2>/dev/null | head
ls $SYS/system/etc/access_token 2>/dev/null | head

echo "############ J. cgroup mount config in init jobs ############"
grep -rn -E 'memcg|cgroup' $SYS/system/etc/init/*.cfg 2>/dev/null | head -20

echo "############ K. H7 init.cfg from system (does it differ from work/w10-configs?) ############"
md5sum $SYS/system/etc/init.cfg /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/w10-configs/init.cfg 2>/dev/null

echo "############ L. what sets bootevent.boot.completed / launcher.ready / sceneboard ############"
grep -rn -E 'bootevent.boot.completed|bootevent.launcher.ready|sceneboard|init.sceneboard' $SYS/system/etc/init/*.cfg $SYS/system/etc/param/*.para $VEN/etc/init/*.cfg 2>/dev/null | head -40

echo "############ M. param size config for bootevent ############"
cat $SYS/system/etc/param/ohos.para.size 2>/dev/null | head -40

echo "############ N. hiview/init plugins in init cfg ############"
grep -rn -E 'plugin|module' $SYS/system/etc/init/*.cfg 2>/dev/null | head -20

echo "############ O. disk layout of data dirs used by core services ############"
for d in data/log data/service data/app data/misc data/local/tmp data/system; do echo "-- /$d"; done
ls $SYS/data 2>/dev/null | head

echo "############ P. render_service NEEDED libs ############"
readelf -d $SYS/system/bin/render_service 2>/dev/null | grep NEEDED | head -40
echo '--- appspawn ---'
readelf -d $SYS/system/bin/appspawn 2>/dev/null | grep NEEDED | head -40
echo '--- samgr ---'
readelf -d $SYS/system/bin/samgr 2>/dev/null | grep NEEDED | head -40
echo '--- hdf_devmgr ---'
readelf -d $SYS/system/bin/hdf_devmgr 2>/dev/null | grep NEEDED | head -40

echo "############ DONE3 ############"

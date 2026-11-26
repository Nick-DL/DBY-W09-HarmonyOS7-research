#!/bin/bash
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/mini-init-design/scripts/donor-survey5.txt
exec > "$OUT" 2>&1
SYS=/var/tmp/w10sys
VEN=/var/tmp/w10mnt-vendor
CHIP=/var/tmp/w10mnt-chip_prod

echo "############ A. imported init-related symbols per core binary ############"
for f in $SYS/system/bin/samgr $SYS/system/bin/sa_main $SYS/system/bin/appspawn \
         $SYS/system/bin/render_service $SYS/system/bin/hdf_devmgr $SYS/system/bin/ueventd \
         $SYS/system/bin/foundation $SYS/system/bin/init $VEN/bin/hdf_devhost; do
  [ -f "$f" ] || continue
  echo "=== $(basename $f) ==="
  readelf --dyn-syms -W "$f" 2>/dev/null | grep -oE '(ServiceSaveFd|ServiceGetFd|ServiceSaveFdWithPoll|GetControlSocket|SystemReadParam|SystemWriteParam|SystemUpdateConstParam|GetParameter|SetParameter|InitParamWorkSpace|LoadPersistParams|StartParamService|InitParamService|GetServiceSocket|NotifyServiceReady|InitSocketCreate|fd_holder|ServiceControl)' | sort | uniq -c
done

echo
echo "############ B. libs carrying param/fdholder client APIs ############"
for lib in libbegetutil.z.so libsystemparam.z.so libbeget_proxy.z.so libinit_module_engine.so; do
  for d in $SYS/system/lib64 $SYS/system/lib64/chipset-sdk-sp $SYS/system/lib64/full $SYS/system/lib64/chipset-sdk; do
    if [ -f "$d/$lib" ]; then
      echo "--- $d/$lib ---"
      readelf --dyn-syms -W "$d/$lib" 2>/dev/null | grep -oE '(ServiceSaveFd|ServiceGetFd|GetControlSocket|SystemReadParam|SystemWriteParam|GetParameter|SetParameter|InitParamWorkSpace|LoadPersistParams|GetServiceSocket|NotifyServiceReady)' | sort | uniq -c
      break
    fi
  done
done

echo
echo "############ C. who references fd_holder strings in binaries ############"
grep -rl 'fd_holder' $SYS/system/bin/ $VEN/bin/ 2>/dev/null | head -10
grep -rl 'fd_holder' $SYS/system/lib64/*.z.so $SYS/system/lib64/chipset-sdk-sp/*.z.so $VEN/lib64/*.z.so 2>/dev/null | head -10

echo
echo "############ D. who references paramservice socket path in binaries ############"
grep -rl 'paramservice' $SYS/system/bin/ $VEN/bin/ 2>/dev/null | head -15
echo '--- libs ---'
grep -rl 'paramservice' $SYS/system/lib64/*.z.so $SYS/system/lib64/chipset-sdk-sp/*.z.so $VEN/lib64/*.so 2>/dev/null | head -15

echo
echo "############ E. init control fd / service control users ############"
grep -rl 'init_control_fd' $SYS/system/bin/ $VEN/bin/ $SYS/system/lib64/*.z.so 2>/dev/null | head -10

echo
echo "############ F. hdf_devmgr hdfconfig files present ############"
ls $SYS/system/etc/hdfconfig/ $VEN/etc/hdfconfig/ $CHIP/etc/hdfconfig/ 2>/dev/null | head -30

echo
echo "############ G. appspawn dynamic NEEDED (already seen) + cgroup/device dirs expected ############"
strings -a $SYS/system/bin/appspawn | grep -E 'sandbox|/dev/|/mnt/|/data/' | sort -u | head -40

echo
echo "############ H. samgr expected dirs ############"
strings -a $SYS/system/bin/samgr | grep -E '^/data/|^/dev/|^/sys/' | sort -u | head -20

echo
echo "############ DONE5 ############"

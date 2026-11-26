#!/bin/bash
# fourth survey: device/socket/library dependencies of the core service set
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/mini-init-design/scripts/donor-survey4.txt
exec > "$OUT" 2>&1
SYS=/var/tmp/w10sys
VEN=/var/tmp/w10mnt-vendor
CHIP=/var/tmp/w10mnt-chip_prod

scan() {
  printf '\n=========== %s ===========\n' "$1"
  echo "--- /dev and /sysfs paths ---"
  strings -a "$1" 2>/dev/null | grep -E '^/dev/|^/sys/|^/proc/|^/data/|^/mnt/|^/vendor/' | sort -u | head -25
  echo "--- socket / unix names ---"
  strings -a "$1" 2>/dev/null | grep -E 'unix/socket|paramservice|fd_holder|/dev/socket' | sort -u | head -10
  echo "--- gpu/display/drm refs ---"
  strings -a "$1" 2>/dev/null | grep -iE 'mali|kgsl|/dev/dri|drm|gralloc|composer|hdf' | sort -u | head -20
}

for f in \
  $SYS/system/bin/samgr \
  $SYS/system/bin/sa_main \
  $SYS/system/bin/appspawn \
  $SYS/system/bin/render_service \
  $SYS/system/bin/hdf_devmgr \
  $SYS/system/bin/ueventd \
  $VEN/bin/hdf_devhost ; do
  [ -f "$f" ] && scan "$f"
done

echo
echo "############ key libs: render/composer/wms/display ############"
for lib in librender_service.z.so librender_service_base.z.so libcomposer.z.so libwms.z.so libdisplay_composer_proxy_1.5.z.so libdisplay_composer_service_1.5.z.so libhdf_platform.z.so libipc_single.z.so libipc.z.so; do
  for d in $SYS/system/lib64 $SYS/system/lib64/module $VEN/lib64 $CHIP/lib64 $SYS/system/lib64/chipset-sdk-sp; do
    if [ -f "$d/$lib" ]; then
      echo "--- $d/$lib ---"
      strings -a "$d/$lib" | grep -E '^/dev/|^/sys/|unix/socket|paramservice|mali|kgsl|/dev/dri|composer|gralloc' | sort -u | head -15
      break
    fi
  done
done

echo
echo "############ mali / msm / drm device nodes expected by h7 gfx stack ############"
for d in $SYS/system/lib64 $VEN/lib64; do
  grep -rl 'mali' $d 2>/dev/null | head -10
done

echo
echo "############ DBY kernel-side graphics interfaces known to project ############"
grep -rn -iE 'kgsl|msm_drm|drm' /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/dt-analysis/*.md 2>/dev/null | head -20

echo
echo "############ access_token kernel device and libs ############"
grep -aoE '/dev/access_token_id|access_token_id' $SYS/system/lib64/*.z.so 2>/dev/null | sort -u | head
ls -la $SYS/system/lib64/libaccesstoken*.so $SYS/system/lib64/*accesstoken* 2>/dev/null | head -10

echo "############ DONE4 ############"

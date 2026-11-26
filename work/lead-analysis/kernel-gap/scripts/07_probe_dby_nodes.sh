#!/bin/bash
# Targeted DBY running-kernel symbol probe for the node families H7 expects.
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/current-kallsyms.txt
SRC=/var/tmp/matepad11-kernel4-reference
probe() {
  local pat="$1"
  local n
  n=$(grep -cE "$pat" "$K" 2>/dev/null || true)
  echo "--- /$pat/ -> $n"
  grep -E "$pat" "$K" 2>/dev/null | awk '{print $3}' | head -12 | tr '\n' ' '; echo
}
echo '=== running DBY kernel symbols (current-kallsyms.txt) ==='
probe 'power_watchdog|pwron_wdt|pon_wdt'
probe 'hw_shutdown_watchdog|shutdown_wdt|hw_reboot_wdt'
probe 'hw_kpwd|kpwd'
probe 'hungtask_user|hung_task_user|userlist'
probe 'bootfail|boot_detector'
probe 'hvb|verify_boot|vab'
probe 'dsmm'
probe 'dma_heap'
probe 'system_heap|ion_system_heap'
probe 'msm_ion|ion_device'
probe 'kgsl_device_create|kgsl_register'
probe 'mdss|msm_drm_init|sde_crtc'
probe 'binderfs_binder_device_create|binder_devices_param'
probe 'cfg80211_register|wlan_'
probe 'slimbus|slim_device'
echo
echo '=== DBY source paths for watchdog/bootfail/hungtask/kpwd ==='
for pat in 'drivers/watchdog/*' 'drivers/platform/msm/*wdt*' 'drivers/hungtask/*' \
           'drivers/shutdown_wdt/*' 'drivers/huawei_platform/power/hw_kstate/*' \
           'drivers/huawei_platform/*/*wdt*' 'drivers/huawei_platform/*/*kpwd*'; do
  echo "--- $pat"; ls -d $SRC/$pat 2>/dev/null | head -8
done
echo
echo '=== DBY source file hits for specific filenames ==='
for name in hungtask_user.c hw_kpwd.c shutdown_wdt_driver.c hw_reboot_wdt.c boot_detector.c \
            bootfail_timer.c hwbootfail_common.c qcom_watchdog*; do
  echo "--- $name"; find "$SRC" -name "$name" 2>/dev/null | sed "s#$SRC/##" | head -5
done
echo
echo '=== DBY source drivers/huawei_platform top ==='
ls "$SRC/drivers/huawei_platform" 2>/dev/null | head -30
echo
echo '=== DBY source drivers/ top (hvb/dsmm/param candidates) ==='
ls "$SRC/drivers" | grep -iE 'hvb|dsmm|param|hdf|hw' | head -20

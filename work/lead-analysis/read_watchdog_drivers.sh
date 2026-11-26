#!/bin/bash
set -u
K=/var/tmp/matepad11-kernel4-reference
echo "########## shutdown_wdt_driver.c ##########"
sed -n '1,200p' "$K/drivers/shutdown_wdt/shutdown_wdt_driver.c"
echo
echo "########## hw_kpwd.c (head 200) ##########"
sed -n '1,200p' "$K/drivers/huawei_platform/power/hw_kstate/hw_kpwd.c"
echo
echo "########## hw_reboot_wdt.c (head 200) ##########"
sed -n '1,200p' "$K/drivers/staging/android/hwlogger/hw_reboot_wdt.c"

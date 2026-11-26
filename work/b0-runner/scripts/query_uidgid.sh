#!/bin/bash
SYS=/var/tmp/w10sys
echo "=== passwd entries needed ==="
for n in root system samgr hdf_devmgr foundation graphics composer_host allocator_host appspawn update app_install gameservice_server input shell; do
  grep -m1 "^$n:" $SYS/system/etc/passwd 2>/dev/null || echo "MISSING passwd: $n"
done
echo
echo "=== group entries needed ==="
for n in root system samgr readproc data_reserve appspawn update app_install gameservice_server tp_host dev_dma_heap dev_memory dev_lcd_backlight oeminfo_nvme_server composer_host allocator_host graphics uhdf_driver; do
  grep -m1 "^$n:" $SYS/system/etc/group 2>/dev/null || echo "MISSING group: $n"
done
echo
echo "=== related service cfg snippets ==="
grep -l -E '"(foundation|render_service|appspawn|composer_host|allocator_host|hdf_devmgr)"' $SYS/system/etc/init/*.cfg /var/tmp/w10mnt-chip_prod/etc/init/hdf_devhost/*.cfg 2>/dev/null

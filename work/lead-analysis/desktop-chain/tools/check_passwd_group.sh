#!/bin/bash
set -u
P=/var/tmp/w10sys/system/etc/passwd
G=/var/tmp/w10sys/system/etc/group
echo "=== passwd key users ==="
for n in samgr foundation system input graphics hdf_devmgr hdf_ext_devmgr composer_host allocator_host tp_host lcd_host sensor_host render_service appspawn root paramwatcher bootanimation device_activate shell ddms access_token; do
  line=$(grep -m1 "^$n:" "$P" 2>/dev/null || true)
  if [ -n "$line" ]; then echo "OK   $line"; else echo "MISS $n"; fi
done
echo
echo "=== group key gids ==="
for n in samgr system input graphics readproc data_reserve dev_dma_heap composer_host allocator_host tp_host lcd_host sensor_host uhdf_driver foundation shell appspawn paramwatcher oeminfo_nvme_server dev_memory dev_lcd_backlight; do
  line=$(grep -m1 "^$n:" "$G" 2>/dev/null || true)
  if [ -n "$line" ]; then echo "OK   $line"; else echo "MISS $n"; fi
done
echo
echo "=== counts ==="
wc -l "$P" "$G"

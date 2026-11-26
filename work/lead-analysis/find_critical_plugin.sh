#!/bin/bash
set -u
echo "=== which init libs mention critical/ondemand ==="
for f in /var/tmp/w10sys/system/lib64/init/*.so /var/tmp/w10sys/system/lib64/init/autorun/*.so; do
  [ -f "$f" ] || continue
  if strings -a "$f" | grep -q 'critical'; then
    echo "--- $f"
    strings -a "$f" | grep -a -i -E 'critical|ondemand|invalid which' | head -8
  fi
done
echo
echo "=== stub_bootdetector we use vs real bootdetector ==="
ls -l /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/stubs/stub_bootdetector.so /var/tmp/w10sys/system/lib64/init/libinit_bootDetector.z.so

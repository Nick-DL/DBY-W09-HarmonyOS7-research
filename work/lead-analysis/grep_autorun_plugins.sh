#!/bin/bash
set -u
A=/var/tmp/w10sys/system/lib64/init/autorun
echo "=== plugins containing reboot/ExecReboot strings ==="
for f in "$A"/*.so; do
  hits=$(strings -a "$f" 2>/dev/null | grep -cE 'ExecReboot|reboot|shutdown|poweroff')
  if [ "$hits" -gt 0 ]; then
    echo "--- $(basename $f): $hits"
    strings -a "$f" 2>/dev/null | grep -E 'ExecReboot|reboot|shutdown|poweroff|/dev/|/proc/sys|timer|Timer|timeout' | head -20
  fi
done

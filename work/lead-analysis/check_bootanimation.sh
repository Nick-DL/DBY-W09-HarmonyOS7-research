#!/bin/bash
set -u
echo "=== graphic.cfg bootanimation / render_service sections ==="
grep -n -B3 -A25 'bootanimation' /var/tmp/w10sys/system/etc/init/graphic.cfg 2>/dev/null | head -60
echo
echo "=== other cfgs mentioning bootanimation ==="
grep -r -l 'bootanimation' /var/tmp/w10sys/system/etc/init/ 2>/dev/null | head
echo
echo "=== bootanimation NEEDED/libs ==="
llvm-readelf -d /var/tmp/w10sys/system/bin/bootanimation 2>/dev/null | grep NEEDED | head
echo
echo "=== bootanimation strings (argv hints) ==="
strings -a /var/tmp/w10sys/system/bin/bootanimation | grep -a -E 'bootanimation|/system|--' | head -20

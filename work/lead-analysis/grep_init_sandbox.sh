#!/bin/bash
set -u
A=/var/tmp/w10sys/system/bin/init
echo "=== strings mentioning sandbox/mksandbox/bind ==="
strings -a "$A" | grep -a -i -E 'sandbox|mksandbox|sand_box' | head -60
echo
echo "=== strings mentioning const.sandbox / persist.sandbox / param names ==="
strings -a "$A" | grep -a -E 'const\.sandbox|persist\..*sandbox|sandbox\.|\.sandbox' | head -30
echo
echo "=== /mnt/sandbox or /data/sandbox paths ==="
strings -a "$A" | grep -a -E '/mnt/sandbox|/data/sandbox|/system/bin/mksandbox|sandbox_root|sandbox-root' | head -20

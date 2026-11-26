#!/bin/bash
set -u
A=/var/tmp/w10sys/system/bin/init
echo "=== strings with 'invalid' ==="
strings -a "$A" | grep -a -i 'invalid' | head -40
echo
echo "=== strings with 'mark' ==="
strings -a "$A" | grep -a -i 'mark' | head -20
echo
echo "=== strings with 'ondemand' ==="
strings -a "$A" | grep -a -i 'ondemand\|on-demand\|on_demand' | head -20
echo
echo "=== strings with 'critical' ==="
strings -a "$A" | grep -a -i 'critical' | head -20

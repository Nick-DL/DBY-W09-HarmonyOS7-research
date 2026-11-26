#!/bin/bash
S=/var/tmp/w10sys
LI=$S/system/lib64/libhilog_inner.so
HD=$S/system/bin/hilogd
echo "=== libhilog_inner: path-ish strings ==="
strings -a "$LI" | grep -a -E 'unix/socket|hilogd|socket' | head -30
echo
echo "=== hilogd: bind/listen paths ==="
strings -a "$HD" | grep -a -E '/dev/unix|/dev/socket|unix/socket|\.server|hilogd\.' | head -40
echo
echo "=== hilogd: socket type hints ==="
strings -a "$HD" | grep -a -E 'SOCK_|SOCKET|SEQPACKET|DATAGRAM|dgram|stream' | head -20
echo
echo "=== check if H7 init starts hilogd cfg ==="
grep -rn 'hilogd' "$S/system/etc/init" 2>/dev/null | head -10

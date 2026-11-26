#!/bin/bash
set -u
echo "=== grep const.sandbox in donor trees (cfg/prop/etc) ==="
grep -r -l 'const\.sandbox' /var/tmp/w10sys/system/etc /var/tmp/w10sys/vendor/etc /var/tmp/w10mnt-vendor/etc /var/tmp/w10rd 2>/dev/null | head -10
echo
echo "=== full context lines ==="
grep -r -a 'const\.sandbox' /var/tmp/w10sys/system/etc /var/tmp/w10sys/vendor/etc /var/tmp/w10mnt-vendor/etc /var/tmp/w10rd 2>/dev/null | head -20
echo
echo "=== init binary strings near sandbox/const: dump props-related ==="
strings -a /var/tmp/w10sys/system/bin/init | grep -a -E 'const\.|persist\.init|ohos\.boot' | head -40
echo
echo "=== check H7 ramdisk cmdline/default params ==="
ls /var/tmp/w10rd 2>/dev/null | head
grep -r -a 'sandbox' /var/tmp/w10rd/*.prop /var/tmp/w10rd/etc 2>/dev/null | head -10

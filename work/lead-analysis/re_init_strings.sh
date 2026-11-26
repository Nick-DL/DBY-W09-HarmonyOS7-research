#!/bin/bash
set -u
A=/var/tmp/w10sys/system/bin/init
echo "=== strings: boot stage / param service / startup_failed ==="
strings -a -t x "$A" | grep -a -E 'boot stage|param service|startup_failed|ExecReboot|boot job|parse config|init finish|INIT_PRE_PARAM' | head -20
echo
echo "=== strings: hook/stage ==="
strings -a -t x "$A" | grep -a -E 'HookMgrExecute|INIT_PRE_PARAM_SERVICE|InitParamService' | head -10
echo
echo "=== init binary size ==="
ls -l "$A"

#!/bin/bash
set -u
S=/var/tmp/w10sys
echo "=== param tools in donor system/bin ==="
ls -l "$S/system/bin/param"* 2>/dev/null
ls "$S/system/bin" | grep -i -E '^param|param$|bootevent' | head
echo
echo "=== strings of param binary (usage) ==="
if [ -f "$S/system/bin/param" ]; then
  strings -a "$S/system/bin/param" | grep -a -E 'usage|get|set|wait|bootevent|param' | head -25
fi
echo
echo "=== init binary strings: bootevent / trigger / job ==="
strings -a "$S/system/bin/init" | grep -a -E 'bootevent|TriggerServices|PostInitTriggers|boot-service|trigger |Add .* to job|ParseCfgByPriority|PostTrigger' | head -30

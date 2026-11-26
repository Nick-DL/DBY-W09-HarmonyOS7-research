#!/bin/bash
S=/var/tmp/w10sys
L=$S/system/lib64/libparaperm_checker.z.so
echo "=== libparaperm_checker strings ==="
strings -a "$L" 2>/dev/null | grep -a -E '__parameters__|param_sec|open|dac|socket|connect|permission|code' | head -40
echo
echo "=== init binary strings near __parameters__ ==="
strings -a "$S/system/bin/init" 2>/dev/null | grep -a -E '__parameters__' -A2 -B2 | head -30
echo
echo "=== param binary strings ==="
strings -a "$S/system/bin/param" 2>/dev/null | grep -a -E '__parameters__|param_sec|dac|socket|/dev/' | head -30

#!/bin/bash
set -u
S=/var/tmp/w10sys
INIT=$S/system/bin/init
CTX=$S/system/lib64/init/libinit_context.z.so
echo "=== mksandbox / sandbox strings in init ==="
strings -a "$INIT" | grep -iE 'mksandbox|sandbox' | head -20
echo
echo "=== in libinit_context ==="
strings -a "$CTX" | grep -iE 'mksandbox|sandbox|chipset|subinit|sub init' | head -30
echo
echo "=== other libs containing mksandbox ==="
grep -r -l 'mksandbox' "$S/system/lib64" "$S/system/bin" 2>/dev/null | head -10
echo
echo "=== init.cfg remaining lines (120-223) ==="
sed -n '120,223p' "$S/system/etc/init.cfg"

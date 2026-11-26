#!/bin/bash
set -u
S=/var/tmp/w10sys
echo "=== files containing kickdog ==="
grep -r -a -l 'kickdog' "$S" 2>/dev/null | head -10
echo
echo "=== files containing OpenInitWatchdogFile ==="
grep -r -a -l 'OpenInitWatchdogFile' "$S" 2>/dev/null | head -10
echo
echo "=== files containing InitWatchdogFile ==="
grep -r -a -l 'InitWatchdogFile' "$S" 2>/dev/null | head -10

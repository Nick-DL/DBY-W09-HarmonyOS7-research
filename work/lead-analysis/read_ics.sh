#!/bin/bash
set -u
F=/tmp/ics.c
wc -l "$F"
echo "=== IsServiceInvalid ==="
grep -n -A30 'IsServiceInvalid' "$F" | head -60
echo "=== lines 640-710 ==="
sed -n '640,710p' "$F"

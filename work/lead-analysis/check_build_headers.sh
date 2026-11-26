#!/bin/bash
B=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/harness-v2/build/ds106
echo "=== build dir files ==="
ls -l "$B" | head
echo "=== headers in build dir ==="
ls -l "$B"/*.h 2>/dev/null | head
echo "=== oprobe in build-dir oobe_ui.h ==="
grep -c oprobe "$B/oobe_ui.h" 2>/dev/null || echo "no file"
echo "=== oprobe strings in init ==="
strings "$B/init" | grep -a oprobe | head
echo "=== build script handling of *.h ==="
grep -n "\.h\|copy" /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/harness-v2/tools/build_probe_image.sh | head -20

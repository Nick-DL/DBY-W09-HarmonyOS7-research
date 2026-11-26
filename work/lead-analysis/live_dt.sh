#!/bin/bash
# Convert the live device tree (dumped from the running device) to DTS and summarize.
set -u
DT=/var/tmp/dtree
mkdir -p "$DT"
if [ ! -d "$DT/base" ]; then
  echo "missing $DT/base"
  exit 1
fi
if [ ! -s "$DT/live.dts" ]; then
  dtc -I fs -O dts "$DT/base" -o "$DT/live.dts" 2>"$DT/dtc.err"
  echo "dtc exit=$?"
fi
ls -l "$DT/live.dts"
head -5 "$DT/dtc.err" 2>/dev/null
echo "=== model / compatible ==="
grep -m 8 -E '^\s*(model|compatible|qcom,board-id|qcom,msm-id) ' "$DT/live.dts" | head -20
echo "=== root nodes count ==="
grep -c '^\t[a-zA-Z0-9_@,.-]* {' "$DT/live.dts" | head -1
echo "=== lcd panel node ==="
awk '/huawei,lcd_panel \{/{f=1} f{print} f&&/^\t\};/{exit}' "$DT/live.dts" | head -40
echo "=== chosen ==="
awk '/chosen \{/{f=1} f{print} f&&/^\t\};/{exit}' "$DT/live.dts" | head -30

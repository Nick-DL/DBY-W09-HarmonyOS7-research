#!/bin/bash
# Survey part 3: latest H7 candidate contents, reports, boot flow scripts.
set -u
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
echo '=== outputs/reports ==='
ls -lat "$ROOT/outputs/reports" 2>/dev/null | head -15
echo
echo '=== newest reports md ==='
find "$ROOT/outputs/reports" -name '*.md' -printf '%TY-%Tm-%Td %TH:%TM %s %p\n' 2>/dev/null | sort -r | head -15
echo
echo '=== candidate-h7-ds70 ==='
find "$ROOT/outputs/candidate-h7-ds70" -maxdepth 2 -type f -printf '%s %p\n' 2>/dev/null | sort -k2 | head -30
echo
echo '=== recent make_v scripts (tail of v62/v61/v60) ==='
for f in make_v62.sh make_v61.sh make_v60.sh; do
  echo "--- $f"; sed -n '1,40p' "$ROOT/work/lead-analysis/$f" 2>/dev/null
done
echo
echo '=== stage_ds70 ==='
cat "$ROOT/work/lead-analysis/stage_ds70.sh" 2>/dev/null
echo
echo '=== grep status/progress docs in outputs (newest 10) ==='
find "$ROOT/outputs" -maxdepth 2 -type f \( -name '*.md' -o -name 'README*' \) -printf '%TY-%Tm-%Td %TH:%TM %s %p\n' 2>/dev/null | sort -r | head -10

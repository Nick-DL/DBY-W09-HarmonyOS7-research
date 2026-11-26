#!/bin/bash
# Finalize task-15 bundle: drop the duplicated pre-rename recovery image,
# regenerate SHA256SUMS, copy reports into work/ for the task record.
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
CAND=$P/outputs/kernel-h7-port/kernel-candidate
WORK=$P/work/kernel-gap/kernel-candidate
rm -f "$CAND/recovery-candidate.img" "$CAND/reports/recovery-candidate-build.json"
mkdir -p "$WORK/reports" "$WORK/logs"
cp -f "$CAND/reports/boot-candidate-build.json" "$CAND/reports/recovery-patched-build.json" \
      "$CAND/reports/config-diff-vs-device.json" "$WORK/reports/"
cp -f "$CAND/manifest.json" "$WORK/reports/candidate-manifest.json"
python3 - <<PY
import hashlib
from pathlib import Path
cand = Path('$CAND')
rows = {}
for f in sorted(cand.rglob('*')):
    if f.is_file() and f.name not in ('SHA256SUMS',):
        rows[str(f.relative_to(cand))] = (f.stat().st_size, hashlib.sha256(f.read_bytes()).hexdigest())
(cand / 'SHA256SUMS').write_text(''.join(f"{h}  {k}\n" for k, (s, h) in rows.items()))
print('SHA256SUMS entries:', len(rows))
for k in ('recovery-patched-kernel.img', 'boot-candidate.img', 'artifacts/Image.gz',
          'stock/recovery-factory.img', 'stock/recovery-factory.img'):
    if k in rows:
        print(f'{k}: {rows[k][1]} ({rows[k][0]} B)')
PY
echo "=== bundle tree ==="
find "$CAND" -maxdepth 2 -type f | sed "s#$CAND/##" | sort
echo
echo "=== work/kernel-gap/kernel-candidate tree ==="
find "$WORK" -maxdepth 2 -type f | sed "s#$WORK/##" | sort

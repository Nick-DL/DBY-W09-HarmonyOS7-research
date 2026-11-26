#!/bin/bash
# Probe feasibility of porting the SM-G986N HarmonyOS 6 reference patches to
# the DBY-W09 4.19.157 source copy. Read-only: uses --dry-run only.
set +e
SRC=/var/tmp/matepad11-kernel4-h7src
REF=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/refs/samsung/SM-G986N-Rom-Space/patches/harmonyos6
cd "$SRC" || exit 1
for f in 0003-dma-buf-name-double-lock.patch 0004-drm-native-display-master.patch \
         0006-msm-gem-flush-new-pages.patch 0007-proc-dsmm-developer.patch \
         0005-codesign-ecdsa-backport.patch; do
  echo "=== $f ==="
  patch -p1 --dry-run --fuzz=3 < "$REF/$f" > "/tmp/dry-$f.log" 2>&1
  echo "exit=$?"
  grep -cE '^Hunk .* FAILED' "/tmp/dry-$f.log" | sed 's/^/failed_hunks=/'
  grep -E '^Hunk [0-9]+ FAILED' "/tmp/dry-$f.log" | head -20
  grep -E "can't find file" "/tmp/dry-$f.log" | head -3
  tail -2 "/tmp/dry-$f.log"
done

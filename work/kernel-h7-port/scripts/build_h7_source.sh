#!/bin/bash
# Build the DBY-W09 4.19.157 HarmonyOS-interface port tree from the pinned
# reference source copy.  Reproducible: resets the disposable work tree from the
# pristine snapshot, applies the reference H6 patches, then the 4.19.157
# adaptations, and finally regenerates the final patch set + hashes.
set -e
W=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/kernel-h7-port
REF=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/refs/samsung/SM-G986N-Rom-Space/patches/harmonyos6
SRC=/var/tmp/matepad11-kernel4-h7src
PRI=/var/tmp/matepad11-kernel4-h7pristine
mkdir -p "$W/logs/rej" "$W/refs-split"

echo '--- 0. reset source tree from pristine snapshot ---'
rsync -a --delete "$PRI"/ "$SRC"/

echo '--- 1. apply reference patches that map 1:1 on 4.19.157 ---'
cd "$SRC"
for f in 0004-drm-native-display-master.patch 0006-msm-gem-flush-new-pages.patch \
         0007-proc-dsmm-developer.patch; do
  patch -p1 --forward --fuzz=3 < "$REF/$f" > "$W/logs/ref-$f.log" 2>&1 \
    || { echo "FAILED reference patch $f"; cat "$W/logs/ref-$f.log"; exit 1; }
  echo "applied $f"
done

echo '--- 2. apply split 0005 code-sign backport (except files replaced below) ---'
python3 "$W/scripts/split_patch.py" "$REF/0005-codesign-ecdsa-backport.patch" \
  "$W/refs-split/0005" > "$W/logs/split-0005.log" 2>&1
for p in "$W"/refs-split/0005/*.patch; do
  base=$(basename "$p")
  case "$base" in
    fs__verity__enable.c.patch) continue ;;   # replaced by portable adaptation
  esac
  rej="$W/logs/rej/ref-$base.rej"
  rm -f "$rej"
  # crypto/ecc.c: the three rejected hunks are the 5.13 constant-time
  # backport in the Samsung base that DBY 4.19.157 does not have; the target
  # form is already present in DBY, so the rejects are expected and benign.
  patch -p1 --forward --fuzz=3 -r "$rej" < "$p" > "$W/logs/ref-$base.log" 2>&1 || true
  if [ -s "$rej" ]; then
    nhunks=$(grep -c '^@@' "$rej")
    if [ "$base" = "crypto__ecc.c.patch" ] && [ "$nhunks" = "3" ]; then
      echo "expected rejects: $base (3 hunks, already in target form)"
    elif [ "$base" = "fs__verity__open.c.patch" ] && [ "$nhunks" = "1" ]; then
      echo "expected rejects: $base (1 hunk, replaced by adaptation)"
    else
      echo "UNEXPECTED rejects in $base:"; cat "$rej"; exit 1
    fi
  fi
done

echo '--- 3. cleanup patch backup files and run 4.19.157 adaptations ---'
find "$SRC" -name '*.orig' -delete
python3 "$W/scripts/port_h7_dby419.py" "$SRC"

echo '--- 4. generate final patches + hashes ---'
python3 "$W/scripts/gen_patches.py" "$W/patches"

echo '--- 5. sanity: patches apply to a fresh reference copy ---'
rm -rf /var/tmp/dby419-patchcheck
rsync -a "$PRI"/ /var/tmp/dby419-patchcheck/
cd /var/tmp/dby419-patchcheck
for p in "$W"/patches/*.patch; do
  patch -p1 --dry-run < "$p" > /tmp/patchcheck-$(basename "$p").log 2>&1 \
    || { echo "PATCH DOES NOT APPLY: $p"; tail -20 /tmp/patchcheck-$(basename "$p").log; exit 1; }
done
echo 'all final patches apply cleanly to the pristine reference tree'


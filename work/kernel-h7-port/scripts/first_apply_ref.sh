#!/bin/bash
# Reset H7 source copy to pristine, then apply the reference H6 patches
# per-file so that 4.19.157 rejects are attributable.
set +e
SRC=/var/tmp/matepad11-kernel4-h7src
PRI=/var/tmp/matepad11-kernel4-h7pristine
W=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/kernel-h7-port
REF=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/refs/samsung/SM-G986N-Rom-Space/patches/harmonyos6
mkdir -p "$W/logs" "$W/logs/rej" "$W/refs-split"
echo "--- reset source ---"
rsync -a --delete "$PRI"/ "$SRC"/
echo "--- split 0005 ---"
python3 "$W/scripts/split_patch.py" "$REF/0005-codesign-ecdsa-backport.patch" "$W/refs-split/0005" > "$W/logs/split-0005.log" 2>&1
tail -3 "$W/logs/split-0005.log"
cd "$SRC" || exit 1
apply_one() {
  local p="$1" tag="$2"
  local rej="$W/logs/rej/$tag.rej"
  rm -f "$rej"
  patch -p1 --forward --fuzz=3 -r "$rej" < "$p" > "$W/logs/apply-$tag.log" 2>&1
  local rc=$?
  local failed=$(grep -cE 'FAILED|ignored' "$W/logs/apply-$tag.log")
  if [ "$rc" -ne 0 ] || [ "$failed" -ne 0 ]; then
    echo "PROBLEM $tag rc=$rc"; grep -E 'FAILED|ignored|Reversed|can.t find' "$W/logs/apply-$tag.log" | head -5
  else
    echo "ok      $tag"
  fi
}
apply_one "$REF/0004-drm-native-display-master.patch" 0004
apply_one "$REF/0006-msm-gem-flush-new-pages.patch" 0006
apply_one "$REF/0007-proc-dsmm-developer.patch" 0007
for p in "$W"/refs-split/0005/*.patch; do
  apply_one "$p" "0005-$(basename "$p" .patch)"
done
echo "--- rejects ---"
ls -la "$W/logs/rej" | grep -v '^total'

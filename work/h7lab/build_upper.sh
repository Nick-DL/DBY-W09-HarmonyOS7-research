#!/bin/bash
# Build a pre-populated overlay upper for the platformsdk symlinks (host side),
# so the device never has to read those erofs targets at lab setup time.
set -eu
S=/var/tmp/w10sys/system/lib64
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab/lab-upper
rm -rf "$OUT"
mkdir -p "$OUT/system/lib64/platformsdk"
count=0; total=0; missing=0
for f in "$S"/platformsdk/*; do
  nm=$(basename "$f")
  tgt="$S/chipset-sdk-sp/$nm"
  if [ -f "$tgt" ]; then
    cp "$tgt" "$OUT/system/lib64/platformsdk/$nm"
    chmod 0755 "$OUT/system/lib64/platformsdk/$nm"
    count=$((count+1)); sz=$(stat -c %s "$tgt"); total=$((total+sz))
  else
    missing=$((missing+1))
  fi
done
echo "copied=$count missing=$missing total_bytes=$total"
du -sh "$OUT"
cd "$OUT"
tar cf /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab/lab-upper.tar .
ls -l /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab/lab-upper.tar

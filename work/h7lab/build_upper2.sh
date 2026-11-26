#!/bin/bash
# Extend the lab overlay-upper seed with the recovery-proven H7 bootfail stubs,
# so H7 init running inside the lab does not reboot Android on boot-failure.
set -eu
S=/var/tmp/w10sys/system/lib64
SRC=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/harness-v2/build/ds100/initramfs
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab/lab-upper
TAR=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab/lab-upper.tar
rm -rf "$OUT"
mkdir -p "$OUT/system/lib64/platformsdk" "$OUT/system/lib64/init"
count=0; total=0; missing=0
for f in "$S"/platformsdk/*; do
  nm=$(basename "$f")
  tgt="$S/chipset-sdk-sp/$nm"
  if [ -f "$tgt" ]; then
    cp "$tgt" "$OUT/system/lib64/platformsdk/$nm"
    chmod 0755 "$OUT/system/lib64/platformsdk/$nm"
    count=$((count+1)); sz=$(stat -c %s "$tgt"); total=$((total+sz))
  else missing=$((missing+1)); fi
done
# bootfail / policy stubs (same files the recovery image used)
cp "$SRC/stub_bootdetector.so" "$OUT/system/lib64/init/libinit_bootDetector.z.so"
cp "$SRC/libload_policy_stub.so" "$OUT/system/lib64/libload_policy.z.so"
cp "$SRC/reboot_trap.so" "$OUT/system/lib64/reboot_trap.so"
cp "$SRC/kick_pid1.so" "$OUT/system/lib64/kick_pid1.so"
cp "$SRC/trace_lite.so" "$OUT/system/lib64/trace_lite.so"
chmod 0755 "$OUT"/system/lib64/*.so "$OUT"/system/lib64/init/*.so
echo "platformsdk copied=$count missing=$missing total_bytes=$total stubs=5"
du -sh "$OUT"
cd "$OUT"
tar cf "$TAR" .
ls -l "$TAR"

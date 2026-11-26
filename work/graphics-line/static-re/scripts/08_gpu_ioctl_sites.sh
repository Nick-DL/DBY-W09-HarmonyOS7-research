#!/bin/bash
# task-20: direct ioctl call-site extraction for the real Kirin GPU userspace ELFs.
set -u
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
EV=$P/work/graphics-line/static-re/evidence
ASM=$P/work/graphics-line/static-re/asm
SYS=/var/tmp/w10sys/system
VEN=/var/tmp/w10mnt-vendor
LOG=$EV/08-gpu-ioctl-sites.txt
: > "$LOG"
scan_one() {
  local f="$1"
  [ -f "$f" ] || { echo "MISSING $f" >> "$LOG"; return; }
  echo "===== $f ($(stat -c%s "$f") B) =====" >> "$LOG"
  echo '--- /dev + gpu strings ---' >> "$LOG"
  strings -a "$f" | grep -aE '^/dev/|/dev/[a-z]|hvgr|maleoon|squid|kgsl|mali|drm|fb0|scene_ctrl|perf_ctrl' | sort -u | head -40 >> "$LOG"
  echo '--- NEEDED ---' >> "$LOG"
  readelf -d "$f" 2>/dev/null | grep NEEDED | sed 's/.*\[//;s/\]//' | tr '\n' ' ' >> "$LOG"; echo >> "$LOG"
  echo '--- ioctl@plt call sites (raw grep) ---' >> "$LOG"
  aarch64-linux-gnu-objdump -d --no-show-raw-insn "$f" 2>/dev/null > /tmp/objdump-one.txt
  grep -n 'ioctl' /tmp/objdump-one.txt | head -60 >> "$LOG"
  echo '--- context of each ioctl call (10 lines back) ---' >> "$LOG"
  for ln in $(grep -n 'ioctl@plt\|<ioctl>' /tmp/objdump-one.txt | cut -d: -f1 | head -20); do
    echo "  ... @line $ln" >> "$LOG"
    sed -n "$((ln-9)),$((ln))p" /tmp/objdump-one.txt >> "$LOG"
  done
  echo >> "$LOG"
}
scan_one "$SYS/lib64/libmaleoon.so"
scan_one "$SYS/lib64/libmaleoon_swapchain.so"
scan_one "$VEN/anco_spec/vendor/lib64/hw/vulkan.hvgr_v350.so"
scan_one "$VEN/anco_spec/vendor/lib64/egl/libmaleoon_v300.so"
scan_one "$VEN/lib64/passthrough/libmaleoon_v300.so"
echo "wrote $LOG"
wc -l "$LOG"

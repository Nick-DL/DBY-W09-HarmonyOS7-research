#!/bin/bash
# task-26: compile/link smoke test for input_bringup_section.h + tree check.
set -u
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
D=$P/work/input-bringup
EV=$D/evidence
mkdir -p "$EV"
{
echo "=== compile smoke ($(date -u +%FT%TZ)) ==="
clang --target=aarch64-linux-gnu -nostdlib -ffreestanding -fno-builtin \
  -fno-stack-protector -fno-pic -O1 -Wall -Wextra -Wno-unused-parameter \
  -I "$D/patch" -c "$D/scripts/ib_compile_smoke.c" -o /tmp/ib_smoke.o 2>&1
echo "COMPILE_EXIT=$?"
if [ -f /tmp/ib_smoke.o ]; then
  aarch64-linux-gnu-ld -static -e _start -o /tmp/ib_smoke.elf /tmp/ib_smoke.o 2>&1
  echo "LINK_EXIT=$?"
  aarch64-linux-gnu-size /tmp/ib_smoke.elf 2>/dev/null
fi
echo
echo '=== evidence of key facts (grep) ==='
echo '--- recovery kmsg: input registration ---'
grep -aE 'input: (input_mt_wrapper|huawei,ts_pen|gpio-keys) as ' \
  "$P"/outputs/flash-readiness/ds95-logs/kmsg.txt 2>/dev/null
echo '--- recovery kmsg: THP probe/recovery markers ---'
grep -aE 'thp_probe: (in|out)|support_vendor_ic_type|recovery_mode =|thp_register_dev|touch_driver_init|thp_setup_irq: disable irq' \
  "$P"/outputs/flash-readiness/ds95-logs/kmsg.txt 2>/dev/null | head -20
echo '--- vendor modules (no touch module) ---'
ls -1 "$P/outputs/baseline-20261107/vendor-modules"/*.ko 2>/dev/null | xargs -n1 basename
echo '--- touch config symbols enabled ---'
grep -E '^CONFIG_(HUAWEI_THP|HUAWEI_TOUCH_SCREEN|HUAWEI_HOST_TS_KIT|INPUT_TOUCHSCREEN|INPUT_EVDEV|HID=|HID_GENERIC|USB_HID|INPUT_MOUSEDEV)' \
  "$P/outputs/baseline-20261107/kernel.config" 2>/dev/null
} > "$EV/02-compile-smoke.txt" 2>&1
echo "wrote $EV/02-compile-smoke.txt"
echo '--- tree ---'
find "$D" -maxdepth 3 -type f | sed "s#$D/##" | sort

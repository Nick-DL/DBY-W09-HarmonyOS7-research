#!/bin/bash
# task-26 recon: recovery input availability (offline evidence).
set -u
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
OUT=$P/work/input-bringup
EV=$OUT/evidence
mkdir -p "$EV"
CFG=$P/outputs/baseline-20261107/kernel.config
K=$P/work/current-kallsyms.txt
{
echo '=== 1) touch / HID / USB-OTG related config (all lines) ==='
grep -E 'CONFIG_(INPUT_TOUCHSCREEN|TOUCHSCREEN|HUAWEI_TS|HUAWEI_TOUCH|THP|HIMAX|NOVATEK|GOODIX|FOCALTECH|SYNAPTICS|INPUT_MT|INPUT_EVDEV|HID=|HID_GENERIC|USB_HID|HID_|USB_DWC3|USB_GADGET|EXTCON|TYPEC|USB_XHCI|USB_STORAGE|USB_ACM|INPUT_MOUSEDEV|MOUSEDEV|INPUT_UINPUT|INPUT_FF)' "$CFG" | sort | head -120
echo
echo '=== 2) touch driver symbols in running kernel kallsyms ==='
for p in 'thp_' 'hw_touch' 'input_mt_wrapper' 'ts_pen' 'himax' 'novatek' 'goodix' 'focaltech' 'synaptics' 'touchscreen' 'input_register_device' 'evdev' 'mousedev' 'usbhid' 'hid_generic' 'dwc3'; do
  echo "--- $p"
  grep -iE " $p" "$K" 2>/dev/null | awk '{print $3}' | head -8 | tr '\n' ' '; echo
done
echo
echo '=== 3) baseline hardware.txt (Android input devices) ==='
cat "$P/outputs/baseline-20261107/hardware.txt" 2>/dev/null
echo
echo '=== 4) recovery kmsg logs: touch/input probe evidence ==='
for f in "$P"/outputs/flash-readiness/ds{87,88,95,96}-logs/kmsg.txt "$P"/outputs/flash-readiness/b0-m3-logs/kmsg.txt; do
  [ -f "$f" ] || continue
  echo "--- $(basename $(dirname "$f"))/kmsg"
  grep -aiE 'touch|thp|input_mt_wrapper|ts_pen|himax|novatek|goodix|input: |input device|event[0-9]|/dev/input|evdev' "$f" | head -25
done
echo
echo '=== 5) OOBE input code (oobe_ui.h / fb_screen.h) ==='
grep -nE 'touch|/dev/input|event[0-9]|ABS_MT|EV_ABS|open\(|oobe' "$P/work/boot-image/h7/oobe_ui.h" | head -60
echo '--- fb_screen.h oobe/touch refs ---'
grep -nE 'oobe|touch|/dev/input|event[0-9]|ABS_MT|EV_ABS' "$P/work/boot-image/h7/fb_screen.h" | head -40
echo
echo '=== 6) preinit v89 OOBE/touch/mknod input integration points ==='
grep -nE 'oobe|touch|/dev/input|input|mknod|sys/class/input|fb_screen_child|fb_child' "$P/work/boot-image/h7/h7_preinit_v89.c" | head -60
echo
echo '=== 7) /vendor/lib/modules references in project (previous analysis) ==='
grep -rn 'lib/modules\|\.ko\b' "$P/work/lead-analysis" "$P/work/kernel-h7-port" 2>/dev/null | head -20
} > "$EV/00-offline-recon.txt" 2>&1
echo "wrote $EV/00-offline-recon.txt"
wc -l "$EV/00-offline-recon.txt"

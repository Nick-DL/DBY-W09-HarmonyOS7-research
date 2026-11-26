#!/bin/bash
# task-26 recon2: THP probe result in recovery kmsg, OOBE scan logic, module inventory offline.
set -u
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
OUT=$P/work/input-bringup
EV=$OUT/evidence
{
echo '=== 1) recovery kmsg: input registration lines ==='
for f in "$P"/outputs/flash-readiness/ds95-logs/kmsg.txt "$P"/outputs/flash-readiness/ds87-logs/kmsg.txt; do
  [ -f "$f" ] || continue
  echo "--- $(basename $(dirname "$f"))/kmsg"
  grep -aE 'input: |input_mt_wrapper|ts_pen|thp_(probe|register|init)|THP.*(success|fail|end|error)|goodix|novatek|ilitek|synaptics' "$f" | head -60
done
echo
echo '=== 2) recovery kmsg: THP probe tail (all THP lines last 50) ==='
grep -aE '\[I/THP\]|\[E/THP\]|\[W/THP\]|thp_' "$P"/outputs/flash-readiness/ds95-logs/kmsg.txt 2>/dev/null | tail -50
echo
echo '=== 3) recovery kmsg: evidences of event/input device creation ==='
grep -aE 'input: .* as /devices|input[0-9]+|event[0-9]|/dev/input|evdev' "$P"/outputs/flash-readiness/ds95-logs/kmsg.txt 2>/dev/null | head -40
echo
echo '=== 4) OOBE touch rescan/parser code detail ==='
grep -nE 'last_scan|rescan|touch_devs|/dev/input|open_touch|oobe_touch_|EVIOCGABS|EVIOCGBIT|event\*|scandir|getdents' "$P/work/boot-image/h7/oobe_ui.h" | head -60
echo
echo '=== 5) v89 fb_screen_child start context (lines 2095-2140) ==='
sed -n '2095,2140p' "$P/work/boot-image/h7/h7_preinit_v89.c"
echo
echo '=== 6) fb_screen_child: OOBE launch timing (fb_screen.h) ==='
grep -nE 'fb_screen_child|fb_oobe_run|use_drm|open_rd\("/no-oobe"|sleep|SPLASH' "$P/work/boot-image/h7/fb_screen.h" | head -40
echo
echo '=== 7) offline copies of vendor modules / .ko in workspace ==='
find "$P" -name '*.ko' -type f 2>/dev/null | head -30
for d in "$P"/work/kernel-h7-port/vendor-modules "$P"/outputs/vendor-modules "$P"/outputs/baseline-20261107/vendor-modules; do
  [ -d "$d" ] && { echo "--- $d"; ls -l "$d" | head -40; }
done
sed -n '1,40p' "$P/work/kernel-h7-port/scripts/check_module_vermagic.sh" 2>/dev/null
echo
echo '=== 8) any vendor module listing captured earlier (kernel-h7-port artifacts) ==='
find "$P/work/kernel-h7-port" "$P/outputs" -iname '*module*' -type f 2>/dev/null | head -20
} > "$EV/01-thp-oobe-recon.txt" 2>&1
echo "wrote $EV/01-thp-oobe-recon.txt"
wc -l "$EV/01-thp-oobe-recon.txt"

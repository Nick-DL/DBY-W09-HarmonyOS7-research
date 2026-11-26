#!/bin/bash
set -u
SYS=/var/tmp/w10sys/system
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui
A=$OUT/assets
X=$OUT/extract/HwStartupGuide/full
H=$OUT/raw/sources-hashes.txt
: > "$H"
echo "=== source hashes ===" | tee -a "$H"
sha256sum "$SYS/app/HwStartupGuide/HwStartupGuide.hap" | tee -a "$H"
echo | tee -a "$H"
echo "--- key config files ---" | tee -a "$H"
for f in "$X/resources/rawfile/page_configs.json" "$X/resources/rawfile/media_configs.json" \
         "$X/resources/rawfile/privacy_statement.json" "$X/resources/rawfile/basic_service_statements.json" \
         "$X/resources/rawfile/enhance_service_statements.json" "$X/resources/rawfile/quick_setup_animate_pad.json" \
         "$X/resources/rawfile/language_animation.json" "$X/resources/rawfile/setting_up_system_animage.json" \
         "$X/resources/rawfile/connecting_to_network_animage.json"; do
  sha256sum "$f" | tee -a "$H"
done
echo | tee -a "$H"
echo "--- OOBE videos (system variant + HAP rawfile) ---" | tee -a "$H"
for v in "$SYS/variant/tablet/base/etc/oobe/resource/video"/*.mp4 "$X/resources/rawfile"/*.mp4; do
  sha256sum "$v" | tee -a "$H"
done
echo | tee -a "$H"
echo "--- fonts ---" | tee -a "$H"
for f in HarmonyOS_Sans.ttf HarmonyOS_Sans_Condensed.ttf HarmonyOS_Sans_SC.ttf; do
  sha256sum "$SYS/fonts/$f" 2>/dev/null | tee -a "$H"
done
echo | tee -a "$H"
echo "--- tool versions ---" | tee -a "$H"
(python3 --version; ffmpeg -version 2>/dev/null | head -1; ffprobe -version 2>/dev/null | head -1) | tee -a "$H"
echo "written $H"

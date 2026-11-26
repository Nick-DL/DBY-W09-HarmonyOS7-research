#!/bin/bash
# Extract representative frames from the H7 OOBE (HwStartupGuide) media, into
# work/oobe-ui/renderer/assets/extracted (our scope only; read-only donor inputs).
set -eu
SRC=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui/extract/HwStartupGuide/full/resources
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui/renderer/assets/extracted
mkdir -p "$OUT"
cd "$OUT"
for pair in "welcome_port_one.mp4:w1" "welcome_port_two.mp4:w2" "ball_bg_port.mp4:ball" "enter_home_port.mp4:home" "welcome_port_one.mp4:w1"; do
  f=${pair%%:*}; tag=${pair##*:}
  [ -f "$SRC/rawfile/$f" ] || continue
  echo "=== $f -> $tag ==="
  ffprobe -v error -select_streams v:0 -show_entries stream=width,height,r_frame_rate,nb_frames,duration -of default=noprint_wrappers=1 "$SRC/rawfile/$f" || true
  ffmpeg -v error -y -i "$SRC/rawfile/$f" -vf "select=eq(n\,0)+eq(n\,30)+eq(n\,60)+eq(n\,90)" -vsync 0 "${tag}_frame_%02d.png" 2>/dev/null || true
  ls -la ${tag}_frame_*.png 2>/dev/null | head -5 || true
done
cp "$SRC/base/media/background.png" "$OUT/oobe_background.png" 2>/dev/null || true
cp "$SRC/base/media/hos_logotype_dark.svg" "$OUT/hos_logotype_dark.svg" 2>/dev/null || true
ls -la "$OUT" | head -30

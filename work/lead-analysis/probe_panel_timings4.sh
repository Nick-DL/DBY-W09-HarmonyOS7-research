#!/system/bin/sh
P=/sys/firmware/devicetree/base/soc/qcom,mdss_mdp@ae00000/lcd_kit_debussy_290_20d_10p9_qcom
echo "=== children of panel node ==="
ls "$P" 2>/dev/null | grep -v '^lcd-kit' | head -30
echo
T=$(ls "$P" 2>/dev/null | grep -i 'display-timings' | head -1)
echo "timing child: $T"
TP="$P/$T"
ls "$TP" 2>/dev/null | head -40
echo "=== timing values ==="
for f in $(ls "$TP" 2>/dev/null | grep -E 'width|height|porch|pulse|clock|fps|skew|sync|type'); do
  echo -n "$f = "
  od -An -tx4 "$TP/$f" 2>/dev/null | head -2
done
echo
echo "=== mdss panel node timing props (the real DSI panel node) ==="
for d in /sys/firmware/devicetree/base/soc/qcom,mdss_mdp@ae00000/qcom,mdss_dsi_*; do
  [ -d "$d" ] || continue
  n=$(basename "$d")
  case "$n" in
    *debussy*|*290*|*nt36523*|*nt36672e*) echo "--- $n"; ls "$d" | grep -E 'timing|panel-type' | head -10;;
  esac
done

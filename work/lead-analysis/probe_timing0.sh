#!/system/bin/sh
T=/sys/firmware/devicetree/base/soc/qcom,mdss_mdp@ae00000/lcd_kit_debussy_290_20d_10p9_qcom/qcom,mdss-dsi-display-timings/timing@0
echo "=== timing@0 props ==="
ls "$T" 2>/dev/null | head -50
echo
for f in $(ls "$T" 2>/dev/null | grep -E 'width|height|porch|pulse|clock|fps|skew|sync'); do
  echo -n "$f = "
  od -An -tx4 "$T/$f" 2>/dev/null | head -2
done

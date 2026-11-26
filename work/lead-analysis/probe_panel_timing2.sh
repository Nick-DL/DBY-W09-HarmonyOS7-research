#!/system/bin/sh
B=/sys/firmware/devicetree/base/soc/qcom,mdss_mdp@ae00000
echo "=== mdp children matching qcom/debussy/290 ==="
ls "$B" 2>/dev/null | grep -iE 'debussy|290|dsi' | head -30
echo
P=/sys/firmware/devicetree/base/soc/qcom,mdss_mdp@ae00000/lcd_kit_debussy_290_20d_10p9_qcom
echo "=== selected lcd-kit props ==="
for f in lcd-kit,panel-bl-max lcd-kit,default-fps lcd-kit,fps-support lcd-kit,resolution-support; do
  if [ -e "$P/$f" ]; then echo -n "$f = "; hexdump -C "$P/$f" | head -2; fi
done
echo "=== look for qcom mdss dsi panel nodes with width/height ==="
for d in "$B"/*; do
  [ -d "$d" ] || continue
  if [ -e "$d/qcom,mdss-dsi-panel-width" ]; then
    n=$(basename "$d")
    echo "--- $n"
    for f in qcom,mdss-dsi-panel-width qcom,mdss-dsi-panel-height \
             qcom,mdss-dsi-h-front-porch qcom,mdss-dsi-h-back-porch qcom,mdss-dsi-h-pulse-width \
             qcom,mdss-dsi-v-front-porch qcom,mdss-dsi-v-back-porch qcom,mdss-dsi-v-pulse-width \
             qcom,mdss-dsi-panel-clockrate qcom,mdss-dsi-panel-framerate qcom,mdss-dsi-panel-type; do
      [ -e "$d/$f" ] && { echo -n "  $f = "; od -An -tu4 "$d/$f" | head -1; }
    done
  fi
done | head -80

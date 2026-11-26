#!/system/bin/sh
P=/sys/firmware/devicetree/base/soc/qcom,mdss_mdp@ae00000/lcd_kit_debussy_290_20d_10p9_qcom
echo "=== panel node props ==="
ls "$P" 2>/dev/null | head -60
for f in qcom,mdss-dsi-panel-width qcom,mdss-dsi-panel-height qcom,mdss-dsi-panel-framerate \
         qcom,mdss-dsi-h-front-porch qcom,mdss-dsi-h-back-porch qcom,mdss-dsi-h-pulse-width \
         qcom,mdss-dsi-h-sync-skew qcom,mdss-dsi-v-front-porch qcom,mdss-dsi-v-back-porch \
         qcom,mdss-dsi-v-pulse-width qcom,mdss-dsi-panel-clockrate qcom,mdss-dsi-panel-type \
         qcom,mdss-dsi-panel-physical-width-dimension qcom,mdss-dsi-panel-physical-height-dimension \
         qcom,mdss-dsi-dsc-version qcom,mdss-dsi-panel-broadcast-mode; do
  if [ -e "$P/$f" ]; then
    echo -n "$f = "; hexdump -C "$P/$f" 2>/dev/null | head -1
  fi
done
echo "=== lcd_panel node ==="
ls /sys/firmware/devicetree/base/huawei,lcd_panel 2>/dev/null | head -20
echo "=== chosen bootargs panel part ==="
tr '\0' '\n' < /sys/firmware/devicetree/base/chosen/bootargs 2>/dev/null | tr ' ' '\n' | grep -i 'panel\|dsi\|lcd' | head -10

#!/system/bin/sh
P=/sys/firmware/devicetree/base/soc/qcom,mdss_mdp@ae00000/lcd_kit_debussy_290_20d_10p9_qcom
echo "=== props matching timing ==="
ls "$P" 2>/dev/null | grep -iE 'width|height|porch|clock|fps|dsc|timing|resolution|panel-type|mode' | head -40
echo
echo "=== values (od -An -tx4 LE) ==="
for f in $(ls "$P" 2>/dev/null | grep -iE 'width|height|porch|clock|fps|dsc|resolution'); do
  echo -n "$f = "
  od -An -tx4 "$P/$f" 2>/dev/null | head -2
done
echo
echo "=== panel-type ==="
cat "$P/qcom,mdss-dsi-panel-type" 2>/dev/null; echo
echo "=== full name node ==="
cat "$P/name" 2>/dev/null; echo

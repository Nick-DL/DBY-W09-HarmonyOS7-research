#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== CONFIG_STRICT_DEVMEM ==="
git -C "$K" grep -n 'CONFIG_STRICT_DEVMEM\|CONFIG_DEVMEM' HEAD -- 'arch/arm64/configs/merge_kona_defconfig' 2>/dev/null | head
echo
echo "=== panel type in DT (dsi_cmd_mode / dsi_video_mode) ==="
git -C "$K" grep -rn 'dsi_cmd_mode\|dsi_video_mode\|,panel-type' HEAD -- 'arch/arm64/boot/dts/vendor/qcom/*.dtsi' 2>/dev/null | head -10
echo
echo "=== lcd_kit panel timing config (may live in dtbo) ==="
git -C "$K" grep -rln 'dsi-panel\|lcd-kit' HEAD -- 'arch/arm64/boot/dts/vendor/qcom/' 2>/dev/null | head -10
echo
echo "=== sde rdump debugfs interfaces ==="
git -C "$K" grep -n 'rdump' HEAD -- 'techpack/display/msm/sde/*.c' 'techpack/display/msm/*.c' 2>/dev/null | head -20

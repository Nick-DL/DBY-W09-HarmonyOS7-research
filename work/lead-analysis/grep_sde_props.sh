#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== sde_crtc property names ==="
git -C "$K" grep -n 'drm_property_create\|"core_clk"\|"input_fence"\|"output_fence"' HEAD -- 'techpack/display/msm/sde/sde_crtc.c' 2>/dev/null | head -40
echo
echo "=== connector property names ==="
git -C "$K" grep -n 'drm_property_create' HEAD -- 'techpack/display/msm/sde/sde_connector.c' 2>/dev/null | head -40
echo
echo "=== standard crtc props creation in drm_crtc.c ==="
git -C "$K" grep -n '"ACTIVE"\|"MODE_ID"\|"OUT_FENCE_PTR"' HEAD -- 'drivers/gpu/drm/drm_crtc.c' 2>/dev/null | head

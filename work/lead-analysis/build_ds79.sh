#!/bin/bash
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
S=/tmp/dbyvdi
rm -rf "$S"
mkdir -p "$S"
cp "$P/work/graphics-vdi/prototype/build/libdisplay_composer_vdi_impl.z.so" "$S/"
cp "$P/work/graphics-vdi/prototype/build/libdisplay_buffer_vdi_impl.z.so" "$S/"
cp "$P/work/graphics-vdi/prototype/build/dby_vdi_selftest" "$S/"
chmod 644 "$S"/*.so
chmod 755 "$S/dby_vdi_selftest"
touch "$S/SELFTEST_ON"
ls -l "$S"
cd "$P"
bash work/harness-v2/tools/build_probe_image.sh --tag ds79 \
  --plan work/lead-analysis/plans/ds79.txt --deadman 120 \
  --base work/boot-image/h7/h7_preinit_v71.c \
  --extra-file "$S/libdisplay_composer_vdi_impl.z.so:/dby-vdi/libdisplay_composer_vdi_impl.z.so" \
  --extra-file "$S/libdisplay_buffer_vdi_impl.z.so:/dby-vdi/libdisplay_buffer_vdi_impl.z.so" \
  --extra-file "$S/dby_vdi_selftest:/dby-vdi/dby_vdi_selftest" \
  --extra-file "$S/SELFTEST_ON:/dby-vdi/SELFTEST_ON" 2>&1 | tail -8

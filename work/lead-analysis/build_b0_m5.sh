#!/bin/bash
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
cd "$P"
bash work/b0-runner/tools/build_b0_image.sh --tag b0-m5 \
  --base work/boot-image/h7/h7_preinit_v75.c \
  --runner-args "--only samgr,hdf_devmgr --delay-ms 25000" \
  2>&1 | tail -4

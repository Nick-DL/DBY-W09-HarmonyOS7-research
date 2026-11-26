#!/bin/bash
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
cd "$P"
bash work/b0-runner/tools/build_b0_image.sh --tag b0-m3 \
  --base work/boot-image/h7/h7_preinit_v74.c \
  --runner-args "--delay-ms 28000 --step-delay-ms 3000" \
  2>&1 | tail -8

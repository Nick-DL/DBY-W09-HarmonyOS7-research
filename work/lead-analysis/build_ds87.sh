#!/bin/bash
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
cd "$P"
bash work/harness-v2/tools/build_probe_image.sh --tag ds87 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 120 \
  --base work/boot-image/h7/h7_preinit_v81.c \
  --extra-file "work/graphics-line/lead-render-trace/librender_trace.so:/librender_trace.so" \
  2>&1 | tail -5

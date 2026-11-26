#!/bin/bash
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
H=$P/work/boot-image/h7
cp "$P/work/lead-analysis/ptrace_block_v100.h" "$H/ptrace_block.h"
cp "$H/h7_preinit_v99.c" "$H/h7_preinit_v100.c"
cd "$P"
bash work/harness-v2/tools/build_probe_image.sh --tag ds112 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v100.c 2>&1 | tail -4

#!/bin/bash
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
cd "$P"
: > /tmp/empty
bash work/harness-v2/tools/build_probe_image.sh --tag ds93 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v86.c \
  --extra-file "work/graphics-line/syscall-probe/librtrace.so:/rdtrace.so" \
  --extra-file "/tmp/empty:/empty" \
  2>&1 | tail -4

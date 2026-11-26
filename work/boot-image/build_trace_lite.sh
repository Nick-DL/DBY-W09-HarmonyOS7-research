#!/bin/bash
# Build the light trace helper.
set -eu
BI=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image
mkdir -p "$BI/h7/stubs"
clang -target aarch64-linux-gnu -nostdlib -fPIC -shared -O2 -fno-stack-protector \
  -Wl,-soname,libh7trace.so -Wl,-e,0 \
  -o "$BI/h7/stubs/libh7trace_lite.so" "$BI/h7/trace_lite.c"
ls -l "$BI/h7/stubs/libh7trace_lite.so"
sha256sum "$BI/h7/stubs/libh7trace_lite.so"

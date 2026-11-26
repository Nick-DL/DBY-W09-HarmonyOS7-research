#!/bin/bash
# Build the diagnostic LD_PRELOAD trace helper.
set -eu
BI=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image
mkdir -p "$BI/h7/stubs"
clang -target aarch64-linux-gnu -nostdlib -fPIC -shared -O2 -fno-stack-protector \
  -Wl,-soname,libh7trace.so -Wl,-e,0 \
  -o "$BI/h7/stubs/libh7trace.so" "$BI/h7/trace_helper.c"
ls -l "$BI/h7/stubs/libh7trace.so"
llvm-readelf -d "$BI/h7/stubs/libh7trace.so" | head -6
sha256sum "$BI/h7/stubs/libh7trace.so"

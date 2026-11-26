#!/bin/bash
# Build the LD_PRELOAD kick helper shared object for aarch64/musl.
set -eu
BI=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image
mkdir -p "$BI/h7/stubs"
clang -target aarch64-linux-gnu -nostdlib -fPIC -shared -O2 -fno-stack-protector \
  -Wl,-soname,libh7kick.so -Wl,-e,0 \
  -o "$BI/h7/stubs/libh7kick.so" "$BI/h7/kick_helper.c"
ls -l "$BI/h7/stubs/libh7kick.so"
llvm-readelf -d "$BI/h7/stubs/libh7kick.so" | head -8
llvm-readelf -S "$BI/h7/stubs/libh7kick.so" | grep -E 'init_array|text|dynsym' 
sha256sum "$BI/h7/stubs/libh7kick.so"

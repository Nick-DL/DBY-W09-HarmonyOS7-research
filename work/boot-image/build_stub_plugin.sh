#!/bin/bash
# Build a minimal aarch64 shared object that replaces a donor init plugin.
# The donor plugins register their behaviour in .init_array constructors, so an
# empty .so means "loads fine, registers nothing".
set -eu
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/stubs
mkdir -p "$OUT"
cat > /var/tmp/stub.c <<'EOF'
/* deliberately empty: no constructors, no exported API */
static const int keep_nonempty = 0x4847;
int *h7_stub_touch(void) { return (int *)&keep_nonempty; }
EOF
clang -target aarch64-linux-gnu -nostdlib -fPIC -shared -O2 \
  -Wl,-soname,libinit_bootDetector.z.so -Wl,-e,0 \
  -o "$OUT/libinit_bootDetector.z.so" /var/tmp/stub.c
ls -l "$OUT/libinit_bootDetector.z.so"
llvm-readelf -d "$OUT/libinit_bootDetector.z.so" | head -12
llvm-readelf --dyn-syms "$OUT/libinit_bootDetector.z.so" | head -12
echo "sha256:"; sha256sum "$OUT/libinit_bootDetector.z.so"

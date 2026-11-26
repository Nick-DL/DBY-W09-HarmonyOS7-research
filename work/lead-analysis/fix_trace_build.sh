#!/bin/bash
set -eu
T=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/lead-render-trace/render_trace.c
python3 - "$T" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
old = 'g_kmsgfd = sys4(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", O_WRONLY | O_CLOEXEC, 0, 0);'
new = 'g_kmsgfd = sys4(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", O_WRONLY | O_CLOEXEC, 0);'
assert old in s, "pattern not found"
s = s.replace(old, new, 1)
p.write_text(s)
print("patched kmsg open")
PY
cd "$(dirname "$T")"
clang --target=aarch64-linux-gnu -shared -fPIC -nostdlib -O2 -o librender_trace.so render_trace.c
ls -l librender_trace.so
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
: > /tmp/empty
bash work/harness-v2/tools/build_probe_image.sh --tag ds92 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v85.c \
  --extra-file "work/graphics-line/lead-render-trace/librender_trace.so:/librender_trace.so" \
  --extra-file "/tmp/empty:/empty" 2>&1 | tail -3

#!/bin/sh
# Same compile-only configuration; never installs or loads modules.
set -eu
root=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
python3 - "$root" <<'PY'
import pathlib,subprocess,sys
root=pathlib.Path(sys.argv[1])
script=(root/'work/build_kernel_compilecheck.sh').read_text()
assert script.count('-j6 Image.gz')==1
subprocess.run(['sh','-c',script.replace('-j6 Image.gz','-j6 modules')],check=True)
PY

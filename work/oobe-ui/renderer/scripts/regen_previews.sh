#!/bin/bash
# regenerate assets, rebuild host harness, rerun tests, convert PPM previews to PNG
set -eu
R=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui/renderer
cd "$R"
time python3 tools/gen_oobe_assets.py 2>&1 | head -3
gcc -O2 -Wall -Wextra -Wno-unused-function -o build/oobe_host oobe_ui.c
./build/oobe_host previews/raw | tail -3
python3 - <<'PY'
from PIL import Image
import os
r='/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui/renderer'
raw=os.path.join(r,'previews','raw')
for n in sorted(os.listdir(raw)):
    if n.endswith('.ppm'):
        Image.open(os.path.join(raw,n)).save(os.path.join(r,'previews',n[:-4]+'.png'))
print('png done')
PY
ls -la previews/*.png | head

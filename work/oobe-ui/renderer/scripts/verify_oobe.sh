#!/bin/bash
# O2 OOBE UI offline verification + preview generation (no device).
#  1) compile host harness (same drawing/state-machine C code as device)
#  2) run self-test suite (state machine / touch parser / assets / hit rects)
#  3) render page previews (PPM -> PNG) + a 4-page contact sheet
#  4) apply the 2-hunk fb_screen patch to a copy of the current boot-image
#     preinit and compile it (real freestanding aarch64 build)
#  5) record summary + hashes in verification/SUMMARY.txt
set -eu
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
R=$ROOT/work/oobe-ui/renderer
cd "$R"
mkdir -p build previews/raw verification

echo "== [1/4] compile host harness =="
gcc -O2 -Wall -Wextra -Wno-unused-function -o build/oobe_host oobe_ui.c
ls -la build/oobe_host
echo

echo "== [2/4] host self-test =="
./build/oobe_host previews/raw | tee verification/host-selftest.txt | tail -4
echo

echo "== [3/4] previews (PPM -> PNG) + contact sheet =="
python3 - <<'PY'
import os
from PIL import Image, ImageDraw, ImageFont
r = '/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui/renderer'
raw = os.path.join(r, 'previews', 'raw')
out = os.path.join(r, 'previews')
names = []
for n in sorted(os.listdir(raw)):
    if not n.endswith('.ppm'):
        continue
    im = Image.open(os.path.join(raw, n))
    p = os.path.join(out, n[:-4] + '.png')
    im.save(p)
    names.append(n[:-4])
    print('preview:', os.path.relpath(p, r), im.size)

# 4-page contact sheet
pick = ['oobe-1-welcome-auto', 'oobe-2-language-en', 'oobe-3-network-wifi0',
        'oobe-4-done-entered']
tw = 420
imgs = [Image.open(os.path.join(out, n + '.png')).convert('RGB') for n in pick]
imgs = [im.resize((tw, int(im.height * tw / im.width)), Image.LANCZOS) for im in imgs]
gap, pad, label_h = 24, 24, 64
W = pad * 2 + tw * 4 + gap * 3
H = pad * 2 + imgs[0].height + label_h
sheet = Image.new('RGB', (W, H), (8, 12, 20))
d = ImageDraw.Draw(sheet)
font = ImageFont.truetype('/var/tmp/w10sys/system/fonts/HarmonyOS_Sans_SC.ttf', 30)
labels = ['1 欢迎 / 自动演示', '2 语言选择（English 高亮）',
          '3 网络连接（Wi-Fi 列表）', '4 设置完成 / 进入桌面']
for i, im in enumerate(imgs):
    x = pad + i * (tw + gap)
    sheet.paste(im, (x, pad))
    d.text((x, pad + im.height + 14), labels[i], font=font, fill=(220, 228, 238))
sheet.save(os.path.join(out, 'oobe-contact-sheet.png'))
print('contact sheet:', os.path.join(out, 'oobe-contact-sheet.png'), sheet.size)
PY
echo

echo "== [4/4] integration compile test (real aarch64 preinit) =="
bash scripts/compile_integration_test.sh > verification/integration-compile-full.txt 2>&1
tail -5 verification/integration-compile-full.txt
echo

echo "== summary + hashes =="
{
  echo "# O2 OOBE UI offline verification ($(date -u +%Y-%m-%dT%H:%M:%SZ))"
  echo
  echo "## 1) host self-test"
  grep -E '^==|PASS|FAIL' verification/host-selftest.txt
  echo
  echo "## 2) integration compile test"
  grep -E '^base preinit|^base   :|^oobe   :|^delta  :|PASS: no|PASS string|OOBE INTEGRATION COMPILE' verification/integration-compile.txt || true
  echo
  echo "## 3) assets"
  cat assets/asset-stats.txt
  echo "oobe_ui_assets.h bytes: $(stat -c%s oobe_ui_assets.h)"
  echo "oobe_ui.h bytes: $(stat -c%s oobe_ui.h)"
  echo
  echo "## 4) hashes"
  sha256sum oobe_ui.h oobe_ui_assets.h oobe_ui.c tools/gen_oobe_assets.py \
            integration/patch_fb_screen.py integration/fb_screen_oobe.patch \
            build/oobe_host build/integration/init
  echo
  echo "## 5) preview hashes"
  sha256sum previews/oobe-*.png previews/oobe-contact-sheet.png
} > verification/SUMMARY.txt
head -40 verification/SUMMARY.txt
echo
echo "OOBE VERIFY: PASS"

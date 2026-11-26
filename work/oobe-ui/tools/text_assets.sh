#!/bin/bash
set -u
SYS=/var/tmp/w10sys/system
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui
A=$OUT/assets
LOG=$OUT/raw/text-assets.log
mkdir -p "$A/text/en" "$A/text/zh"
: > "$LOG"
exec > >(tee -a "$LOG") 2>&1

echo "=== [1] reset curated zh/ja lists ==="
python3 - "$OUT" <<'PY'
import sys
from pathlib import Path
root=Path(sys.argv[1]); src=root/"assets/strings/ui-strings-zh.txt"
lines=[l.strip() for l in src.read_text(encoding='utf-8',errors='replace').splitlines() if l.strip()]
ja_forms=["選択","設定","言語","利用規約","処理","情報","事業者","基本的","確認","有効","終了","続行",
          "自動","作成","小売","店","処理中","使用","拡大","縮小","移動","端末","再起動","問題","発生",
          "支援","接続中","検索中","現在","以降","実行","配置","設置中","同意","条件","個人情報","保護",
          "関連","提供","下層","接続","必要","機密性","動作","参照","処理方法","機能","一覧","転送","認証",
          "自動検出","分析","位置情報","通信事業者","電話番号","送受信","撮影","一般的","起動","通信","内容",
          "強化","有効化","選択済","極大","特大","標準","緊急通報","文字","画面","設定"]
zh=[]; ja=[]
for s in lines:
    if any(f in s for f in ja_forms) and not any(w in s for w in ["选择","语言","设置","欢迎","确认","退出","重启","字体","网络","隐私","条款","设备","服务","用户","应用","数据","位置","更新","升级","完成","跳过","加载","连接","返回","继续","同意","声明","协议"]):
        ja.append(s)
    else:
        zh.append(s)
(root/"assets/strings/ui-strings-zh-hans.txt").write_text('\n'.join(zh),encoding='utf-8')
(root/"assets/strings/ui-strings-ja.txt").write_text('\n'.join(ja),encoding='utf-8')
print("zh:",len(zh),"ja:",len(ja))
print(zh[:30])
PY

echo
echo "=== [2] curated EN strings (heuristic from values block) ==="
python3 - "$OUT" <<'PY'
import re,sys
from pathlib import Path
root=Path(sys.argv[1])
lines=[l.rstrip('\n').strip() for l in (root/"raw/resources-index-strings.txt").read_text(errors='replace').splitlines()]
manual=[
 "Welcome","Select language","Choose your language","Next","Back","Continue","Skip",
 "Region","Select your region","Quick setup","Connect to a network","Connect to Wi-Fi",
 "Wi-Fi","WLAN","Skip for now","Setting up your device","This may take a few minutes",
 "Before you start","HarmonyOS Privacy Statement","User Agreement","Basic services",
 "Enhanced services","Agree and continue","Read and agree to the terms below",
 "Enable all","View details","Restart device","Something went wrong. Please restart your device.",
 "Unfold your phone to continue","Cancel","Loading","Exit","Are you sure you want to exit?",
 "Loading system data","System loading timed out","Tap the button below to restart your device",
 "Font size","Enlarge font size","Reduce font size","Set font size","Do you know how to adjust the font size?",
 "Drag the slider to adjust the font size","Welcome to your desktop","Ask Xiao Yi for Help",
 "Device activation","Activating device","Automatic configuration","Manual configuration",
 "No network connection","Initialization timeout","New user","Start new user",
 "Only available in retail stores. Please don't use the device during this process.",
]
# heuristic EN sentences from raw dump: contains space, letters, starts uppercase, no paths/keys
cands=[]
for s in lines:
    if len(s)<4 or len(s)>220: continue
    if not re.search(r'[A-Za-z]', s): continue
    if re.search(r'(resources/|\.(png|svg|jpg|mp4|json|js|html|css|ttf|abc)|%[0-9$]|_|/)', s): continue
    if re.fullmatch(r'[A-Za-z0-9 .,:;!?\'"()\-/&+]+', s) and ' ' in s and s[0].isupper():
        cands.append(s)
seen=set(); final=[]
for s in manual+cands:
    if s not in seen:
        seen.add(s); final.append(s)
(root/"assets/strings/ui-strings-en-curated.txt").write_text('\n'.join(final),encoding='utf-8')
print("en curated:",len(final))
PY
head -60 "$A/strings/ui-strings-en-curated.txt"

echo
echo "=== [3] render text PNGs (EN: HarmonyOS Sans, ZH: HarmonyOS Sans SC) ==="
python3 - "$OUT" <<'PY'
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
root=Path(sys.argv[1]); A=root/"assets"
en_font=A/"fonts/HarmonyOS_Sans.ttf"
zh_font=Path("/var/tmp/w10sys/system/fonts/HarmonyOS_Sans_SC.ttf")
def load(p,size):
    try: return ImageFont.truetype(str(p),size)
    except Exception: return ImageFont.load_default()
def render(text,font_path,px,out):
    f=load(font_path,px)
    tmp=Image.new("RGBA",(10,10)); d=ImageDraw.Draw(tmp)
    bbox=d.textbbox((0,0),text,font=f)
    w=max(1,bbox[2]-bbox[0]+8); h=max(1,bbox[3]-bbox[1]+8)
    im=Image.new("RGBA",(w,h),(0,0,0,0)); dd=ImageDraw.Draw(im)
    dd.text((4-bbox[0],4-bbox[1]),text,font=f,fill=(255,255,255,255))
    im.save(out)
    return im.size
en=[("welcome","Welcome"),("select-language","Select language"),("region","Region"),
    ("quick-setup","Quick setup"),("connect-wifi","Connect to Wi-Fi"),("skip","Skip"),
    ("next","Next"),("back","Back"),("continue","Continue"),("agree-continue","Agree and continue"),
    ("basic-services","Basic services"),("enhanced-services","Enhanced services"),
    ("setting-up","Setting up your device"),("enter-home","Welcome to your desktop"),
    ("restart-device","Restart device"),("privacy","HarmonyOS Privacy Statement"),
    ("user-agreement","User Agreement"),("connect-network-desc","Connect to a network to continue"),
    ("font-size","Font size"),("loading","Loading…")]
zh=[("welcome","欢迎使用"),("select-language","选择语言"),("region","选择地区"),
    ("quick-setup","快速设置"),("connect-wifi","连接 WLAN"),("skip","跳过"),
    ("next","下一步"),("back","返回"),("continue","继续"),("agree-continue","同意并继续"),
    ("basic-services","基本服务"),("enhanced-services","增强服务与用户体验改进"),
    ("setting-up","正在设置你的设备"),("enter-home","欢迎进入桌面"),
    ("restart-device","重启设备"),("privacy"," HarmonyOS 隐私声明"),
    ("font-size","字体大小"),("loading","正在加载…")]
for slug,text in en:
    for scale,name in ((1,"@1x"),(2,"@2x")):
        render(text,en_font,24*scale,A/"text/en"/f"text-en-{slug}{name}.png")
for slug,text in zh:
    for scale,name in ((1,"@1x"),(2,"@2x")):
        render(text,zh_font,24*scale,A/"text/zh"/f"text-zh-{slug}{name}.png")
print("text pngs done: en",len(en)*2,"zh",len(zh)*2)
PY
ls "$A/text/en" | head; ls "$A/text/zh" | head
cat > "$A/text/README.md" <<'EOF'
# Pre-rendered OOBE text (for the DBY preinit 2D renderer)

Rendered offline with H7 donor fonts (PIL truetype):
- EN: `/system/fonts/HarmonyOS_Sans.ttf`
- ZH: `/system/fonts/HarmonyOS_Sans_SC.ttf`

Files: `text-<lang>-<slug>@1x.png` (24px cap ~ 12vp@2x layout) and `@2x` (48px ~ 24fp*2).
White text with alpha; place over the dark OOBE backgrounds. Regenerate/extend with
`tools/extract/`... see `SOURCES.md` (script `tools/text_assets.sh` in work/oobe-ui).

These are convenience assets; the true UI uses system font stack at runtime
(font sizes from resource index: 10/12/14/16/18/20/21/24/28/35/36/46/50 fp; see `../specs/sizes.txt`).
EOF

echo
echo "=== [4] regenerate MANIFEST ==="
python3 - "$OUT" <<'PY'
import hashlib,sys
from pathlib import Path
from PIL import Image
root=Path(sys.argv[1]); A=root/"assets"
rows=[]
for p in sorted(A.rglob('*')):
    if not p.is_file() or p.name=='MANIFEST.md': continue
    rel=p.relative_to(A); h=hashlib.sha256(p.read_bytes()).hexdigest(); dim=""
    if p.suffix.lower() in ('.png','.jpg','.jpeg'):
        try: im=Image.open(p); dim=f"{im.width}x{im.height}"
        except Exception: pass
    rows.append((str(rel),p.stat().st_size,dim,h))
lines=["# OOBE assets manifest (H7 HwStartupGuide v7.0.0.145)","",
       "| file | bytes | dim | sha256 |","|---|---|---|---|"]
for rel,size,dim,h in rows: lines.append(f"| `{rel}` | {size} | {dim} | `{h}` |")
(A/"MANIFEST.md").write_text("\n".join(lines)+"\n",encoding='utf-8')
print("manifest rows:",len(rows))
PY
find "$A" -type f | wc -l; du -sh "$A"

#!/bin/bash
set -u
SYS=/var/tmp/w10sys/system
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui
A=$OUT/assets
X=$OUT/extract/HwStartupGuide/full
RAW=$OUT/raw
mkdir -p "$A"/{fonts,specs,images/png-4x,images/canvas}
LOG=$OUT/raw/finalize-assets.log
: > "$LOG"
exec > >(tee -a "$LOG") 2>&1

echo "=== [1] split CJK strings into zh vs ja (kana heuristic) ==="
python3 - "$OUT" <<'PY'
import re,sys
from pathlib import Path
root=Path(sys.argv[1]); src=root/"assets/strings/ui-strings-zh.txt"
lines=[l.rstrip('\n') for l in src.read_text(encoding='utf-8',errors='replace').splitlines()]
kana=re.compile(r'[\u3040-\u30ff]')
han=re.compile(r'[\u4e00-\u9fff]')
zh=[]; ja=[]; other=[]
for s in lines:
    s=s.strip()
    if not s: continue
    if kana.search(s): ja.append(s)
    elif han.search(s): zh.append(s)
    else: other.append(s)
(root/"assets/strings/ui-strings-zh-hans.txt").write_text('\n'.join(zh),encoding='utf-8')
(root/"assets/strings/ui-strings-ja.txt").write_text('\n'.join(ja),encoding='utf-8')
print("zh-ish:",len(zh),"ja-ish:",len(ja),"other:",len(other))
print("zh sample:", zh[:15])
print("ja sample:", ja[:10])
PY

echo
echo "=== [2] parse resource values (colors / vp / fp) with key adjacency ==="
python3 - "$OUT" <<'PY'
import re,sys,json
from pathlib import Path
root=Path(sys.argv[1])
lines=[l.rstrip('\n').strip() for l in (root/"raw/resources-index-strings.txt").read_text(errors='replace').splitlines()]
key_re=re.compile(r'^[a-zA-Z][a-zA-Z0-9_]{2,}$')
val_re=re.compile(r'^(#[0-9A-Fa-f]{3,8}|[0-9]+(?:\.[0-9]+)?(?:vp|fp|px|%))$')
recs=[]
for i,s in enumerate(lines):
    if not val_re.match(s): continue
    # look around for a plausible key (snake_case preferred)
    cands=[]
    for j in range(max(0,i-6), min(len(lines), i+7)):
        if j==i: continue
        t=lines[j]
        if re.fullmatch(r'[a-z][a-z0-9_]{2,}', t):
            cands.append((abs(j-i),t))
    cands.sort()
    key=cands[0][1] if cands else ""
    recs.append({"key":key,"value":s,"dist":cands[0][0] if cands else -1})
(root/"assets/specs/resource-values.json").write_text(json.dumps(recs,ensure_ascii=False,indent=1),encoding='utf-8')
colors=sorted({r["value"] for r in recs if r["value"].startswith("#")})
sizes=sorted({r["value"] for r in recs if not r["value"].startswith("#")}, key=lambda x: x)
(root/"assets/specs/palette.txt").write_text("\n".join(colors)+"\n",encoding='utf-8')
(root/"assets/specs/sizes.txt").write_text("\n".join(sizes)+"\n",encoding='utf-8')
print("value records:",len(recs))
print("colors:",colors)
print("sizes:",sizes)
PY

echo
echo "=== [3] H7 fonts: list & copy HarmonyOS Sans ==="
find "$SYS" -maxdepth 4 -type d -iname '*font*' 2>/dev/null | head -10
ls -la "$SYS/fonts" 2>/dev/null | head -40
find "$SYS" -maxdepth 5 \( -iname '*.ttf' -o -iname '*.otf' \) 2>/dev/null | head -40
for f in $(find "$SYS" -maxdepth 5 \( -iname '*.ttf' -o -iname '*.otf' \) 2>/dev/null | head -8); do
  cp -f "$f" "$A/fonts/" && echo "  copied $(basename "$f")"
done
ls -la "$A/fonts"

echo
echo "=== [4] canvas-ready PNGs (1600x2560 portrait @2x vp) ==="
python3 - "$OUT" <<'PY'
import sys, json
from pathlib import Path
from PIL import Image, ImageDraw
root=Path(sys.argv[1]); A=root/"assets"
frames=A/"frames"; png=A/"images/png"; canvas=A/"images/canvas"
canvas.mkdir(parents=True,exist_ok=True)
W,H=1600,2560

def cover(im, w=W, h=H):
    sw,sh=im.size
    s=max(w/sw,h/sh)
    im2=im.resize((max(1,int(sw*s+0.5)), max(1,int(sh*s+0.5))), Image.LANCZOS)
    x=(im2.width-w)//2; y=(im2.height-h)//2
    return im2.crop((x,y,x+w,y+h))

def save(im,name):
    p=canvas/name; im.save(p,"PNG"); print("  saved",p.name,im.size)
    return p

# welcome / enter-home / ball backgrounds from portrait videos
mapping={
 "oobe-welcome-bg-one.png":"welcome_port_one-last.png",
 "oobe-welcome-bg-two-a.png":"welcome_port_two-t0.2.png",
 "oobe-welcome-bg-two-b.png":"welcome_port_two-t2.0.png",
 "oobe-welcome-bg-two-c.png":"welcome_port_two-last.png",
 "oobe-ball-bg.png":"ball_bg_port-last.png",
 "oobe-enter-home-a.png":"enter_home_port-t1.0.png",
 "oobe-enter-home-b.png":"enter_home_port-last.png",
}
for out,src in mapping.items():
    p=frames/src
    if p.exists():
        save(cover(Image.open(p).convert("RGB")), out)
    else:
        print("  MISSING frame",src)

# logos / icons scaled 4x for 24px icons; logo keep alpha
if (png/"hos_logotype_dark.png").exists():
    im=Image.open(png/"hos_logotype_dark.png").convert("RGBA")
    ratio=760/im.width
    im=im.resize((760,int(im.height*ratio)),Image.LANCZOS)
    save(im,"oobe-logo-harmonyos.png")
if (A/"reference/h7-huawei-wordmark.png").exists():
    im=Image.open(A/"reference/h7-huawei-wordmark.png").convert("RGBA")
    ratio=700/im.width
    im=im.resize((700,int(im.height*ratio)),Image.LANCZOS)
    save(im,"oobe-logo-huawei.png")
for name in ("ic_back","ic_circle_back","ic_close","ic_public_arrow_right","ic_fingerprint",
             "ic_font_size_add","ic_font_size_minuses","icon_select_region","icon_basic_and_term"):
    p=png/(name+".png")
    if p.exists():
        im=Image.open(p).convert("RGBA")
        im=im.resize((im.width*4,im.height*4),Image.LANCZOS)
        im.save(A/"images/png-4x"/(name+"@4x.png"))
        print("  icon4x",name, im.size)

# primary button (OH blue #0a59f7, radius 28vp, height 56vp @2x)
btn=Image.new("RGBA",(800,112),(0,0,0,0))
d=ImageDraw.Draw(btn)
d.rounded_rectangle([0,0,799,111],radius=56,fill=(10,89,247,255))
btn.save(canvas/"oobe-btn-primary-800x112.png"); print("  saved oobe-btn-primary-800x112.png")
# secondary (white 40% alpha, border)
btn2=Image.new("RGBA",(800,112),(0,0,0,0))
d=ImageDraw.Draw(btn2)
d.rounded_rectangle([1,1,798,110],radius=56,fill=(255,255,255,102),outline=(255,255,255,153),width=2)
btn2.save(canvas/"oobe-btn-secondary-800x112.png"); print("  saved oobe-btn-secondary-800x112.png")
# dark card background (for language list): #4D FFFFFF on dark
card=Image.new("RGBA",(720,160),(0,0,0,0))
d=ImageDraw.Draw(card)
d.rounded_rectangle([0,0,719,159],radius=56,fill=(255,255,255,77))
card.save(canvas/"oobe-card-language-720x160.png"); print("  saved oobe-card-language-720x160.png")

# simple full-page reference composite: ball bg + harmonyos logo + primary button
if (canvas/"oobe-ball-bg.png").exists() and (canvas/"oobe-logo-harmonyos.png").exists():
    base=Image.open(canvas/"oobe-ball-bg.png").convert("RGBA")
    logo=Image.open(canvas/"oobe-logo-harmonyos.png").convert("RGBA")
    base.alpha_composite(logo,((W-logo.width)//2,420))
    btnimg=Image.open(canvas/"oobe-btn-primary-800x112.png").convert("RGBA")
    base.alpha_composite(btnimg,((W-btnimg.width)//2,H-320))
    base.convert("RGB").save(canvas/"oobe-page-reference-welcome-1600x2560.png")
    print("  saved oobe-page-reference-welcome-1600x2560.png")
PY
ls -la "$A/images/canvas" | head -30

echo
echo "=== [5] manifest ==="
python3 - "$OUT" <<'PY'
import hashlib,sys
from pathlib import Path
from PIL import Image
root=Path(sys.argv[1]); A=root/"assets"
rows=[]
for p in sorted(A.rglob('*')):
    if not p.is_file(): continue
    rel=p.relative_to(A)
    if rel.name in ('MANIFEST.md',): continue
    h=hashlib.sha256(p.read_bytes()).hexdigest()
    dim=""
    if p.suffix.lower() in ('.png','.jpg','.jpeg'):
        try:
            im=Image.open(p); dim=f"{im.width}x{im.height}"
        except Exception: pass
    rows.append((str(rel), p.stat().st_size, dim, h))
lines=["# OOBE assets manifest (H7 HwStartupGuide v7.0.0.145)","",
       "| file | bytes | dim | sha256 |","|---|---|---|---|"]
for rel,size,dim,h in rows:
    lines.append(f"| `{rel}` | {size} | {dim} | `{h}` |")
(A/"MANIFEST.md").write_text("\n".join(lines)+"\n",encoding='utf-8')
print("manifest rows:",len(rows))
PY
echo "=== done ==="
find "$A" -type f | wc -l; du -sh "$A"

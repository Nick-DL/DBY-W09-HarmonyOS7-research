#!/bin/bash
set -u
SYS=/var/tmp/w10sys/system
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui
A=$OUT/assets
LOG=$OUT/raw/extras.log
mkdir -p "$A/images/lottie" "$A/mocks"
: > "$LOG"
exec > >(tee -a "$LOG") 2>&1

echo "=== [1] extract embedded base64 PNGs from Lottie JSONs ==="
python3 - "$OUT" <<'PY'
import base64,json,re,sys
from pathlib import Path
root=Path(sys.argv[1]); cfg=root/"assets/configs"; out=root/"assets/images/lottie"
out.mkdir(parents=True,exist_ok=True)
n=0
for p in sorted(cfg.glob('*.json')):
    try: d=json.loads(p.read_text(encoding='utf-8'))
    except Exception: continue
    if not isinstance(d,dict): continue
    for i,a in enumerate(d.get('assets') or []):
        u=a.get('p') if isinstance(a,dict) else None
        if not u or not isinstance(u,str): continue
        m=re.match(r'data:image/(png|jpeg);base64,(.*)$',u,re.S)
        if not m: continue
        ext='png' if m.group(1)=='png' else 'jpg'
        data=base64.b64decode(m.group(2))
        fn=f"{p.stem}-asset{i}.{ext}"
        (out/fn).write_bytes(data); n+=1
print("embedded lottie images:",n)
PY
ls -la "$A/images/lottie" | head -20

echo
echo "=== [2] generate OOBE page mocks (English sample text, HarmonyOS Sans) ==="
python3 - "$OUT" <<'PY'
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
root=Path(sys.argv[1]); A=root/"assets"; C=A/"images/canvas"; M=A/"mocks"
M.mkdir(parents=True,exist_ok=True)
W,H=1600,2560
BLUE=(10,89,247); WHITE=(255,255,255); GRAY=(102,102,102); DARK=(0,0,0)
font_path=A/"fonts/HarmonyOS_Sans.ttf"
def F(size):
    try: return ImageFont.truetype(str(font_path), size)
    except Exception: return ImageFont.load_default()
def bg(name):
    p=C/name
    if p.exists(): return Image.open(p).convert("RGBA")
    return Image.new("RGBA",(W,H),(0,0,0,255))
def center_text(d, y, text, font, fill):
    w=d.textlength(text,font=font)
    d.text(((W-w)/2,y),text,font=font,fill=fill)
def button(d, y, text, primary=True):
    bw,bh=800,112; x=(W-bw)//2
    btn=Image.open(C/("oobe-btn-primary-800x112.png" if primary else "oobe-btn-secondary-800x112.png")).convert("RGBA")
    base.alpha_composite(btn,(x,y))
    f=F(40); tw=d.textlength(text,font=f)
    d.text((x+(bw-tw)/2, y+30), text, font=f, fill=(255,255,255) if primary else (255,255,255))

# mock 1: welcome
base=bg("oobe-welcome-bg-two-b.png").copy(); d=ImageDraw.Draw(base)
logo=C/"oobe-logo-harmonyos.png"
if logo.exists():
    lg=Image.open(logo).convert("RGBA")
    base.alpha_composite(lg,((W-lg.width)//2, 300))
f1=F(64); f2=F(36)
center_text(d, 520, "Welcome", f1, WHITE)
center_text(d, 620, "HarmonyOS 5", f2, (255,255,255,220))
center_text(d, 760, "A new way to interact with your devices", f2, (255,255,255,200))
button(d, H-330, "Continue")
base.convert("RGB").save(M/"oobe-mock-01-welcome-1600x2560.png")

# mock 2: language select
base=bg("oobe-ball-bg.png").copy(); d=ImageDraw.Draw(base)
center_text(d, 220, "Select language", F(64), WHITE)
center_text(d, 330, "Choose the language for your device", F(34), (255,255,255,200))
items=["English (United States)","简体中文","日本語","Español"]
y=520
for i,it in enumerate(items):
    card=Image.open(C/"oobe-card-language-720x160.png").convert("RGBA")
    base.alpha_composite(card,((W-720)//2,y))
    f=F(40); tw=d.textlength(it,font=f)
    d.text(((W-tw)/2,y+52),it,font=f,fill=WHITE if i==0 else (255,255,255,230))
    if i==0:
        d.ellipse([(W+720)//2-70,y+72,(W+720)//2-34,y+108],fill=BLUE)
    y+=190
button(d, H-330, "Next")
base.convert("RGB").save(M/"oobe-mock-02-language-1600x2560.png")

# mock 3: quick setup / network
base=bg("oobe-ball-bg.png").copy(); d=ImageDraw.Draw(base)
center_text(d, 240, "Quick setup", F(64), WHITE)
center_text(d, 350, "Connect to a Wi-Fi network to continue", F(34), (255,255,255,210))
# wifi cards
for i,t in enumerate(["HUAWEI-5G","Home_2.4G","Guest"]):
    card=Image.open(C/"oobe-card-language-720x160.png").convert("RGBA")
    base.alpha_composite(card,((W-720)//2, 540+i*190))
    f=F(40); d.text(((W-d.textlength(t,font=f))//2, 592+i*190), t, font=f, fill=WHITE)
button(d, H-330, "Connect")
base.convert("RGB").save(M/"oobe-mock-03-quicksetup-1600x2560.png")

# mock 4: privacy / basic services
base=bg("oobe-ball-bg.png").copy(); d=ImageDraw.Draw(base)
center_text(d, 220, "Before you start", F(60), WHITE)
center_text(d, 330, "Read and agree to the terms below", F(34), (255,255,255,210))
card=Image.open(C/"oobe-card-language-720x160.png").convert("RGBA")
items=[("HarmonyOS Privacy Statement", True),("User Agreement", True),("Basic services", True)]
y=500
for t,chk in items:
    c=Image.open(C/"oobe-card-language-720x160.png").convert("RGBA")
    base.alpha_composite(c,((W-720)//2,y))
    d.rectangle([(W-720)//2+40,y+58,(W-720)//2+84,y+102],outline=WHITE,width=3)
    if chk: d.line([(W-720)//2+48,y+82,(W-720)//2+62,y+96,(W-720)//2+80,y+62],fill=BLUE,width=6)
    d.text(((W-720)//2+120,y+55),t,font=F(36),fill=WHITE)
    y+=170
button(d, H-330, "Agree and continue")
base.convert("RGB").save(M/"oobe-mock-04-privacy-1600x2560.png")

# mock 5: setting up / enter home
base=bg("oobe-enter-home-b.png").copy(); d=ImageDraw.Draw(base)
center_text(d, 300, "Setting up your device", F(60), WHITE)
center_text(d, 420, "This may take a few minutes", F(34), (255,255,255,210))
d.arc([(W//2)-80,720,(W//2)+80,880],0,300,fill=BLUE,width=12)
base.convert("RGB").save(M/"oobe-mock-05-settingup-1600x2560.png")
print("mocks written")
PY
ls -la "$A/mocks"

echo
echo "=== [3] regenerate MANIFEST ==="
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

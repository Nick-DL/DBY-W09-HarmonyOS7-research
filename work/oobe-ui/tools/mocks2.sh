#!/bin/bash
set -u
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui
A=$OUT/assets
LOG=$OUT/raw/mocks2.log
: > "$LOG"
exec > >(tee -a "$LOG") 2>&1

python3 - "$OUT" <<'PY'
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
root=Path(sys.argv[1]); A=root/"assets"; C=A/"images/canvas"; M=A/"mocks"
M.mkdir(parents=True,exist_ok=True)
W,H=1600,2560
BLUE=(10,89,247); WHITE=(255,255,255); GRAY=(102,102,102); BLACK=(0,0,0)
en_path=A/"fonts/HarmonyOS_Sans.ttf"
zh_path=Path("/var/tmp/w10sys/system/fonts/HarmonyOS_Sans_SC.ttf")
def F(path,size):
    try: return ImageFont.truetype(str(path),size)
    except Exception: return ImageFont.load_default()
def bg(name):
    p=C/name
    if p.exists(): return Image.open(p).convert("RGBA")
    return Image.new("RGBA",(W,H),(0,0,0,255))
def luminance(im):
    g=im.convert("L").resize((64,64))
    px=list(g.getdata())
    return sum(px)/len(px)
def style(im):
    """returns (text_color, subtitle_color, card_fill, card_outline) for readability"""
    L=luminance(im)
    if L>140:  # light background -> dark text, subtle dark cards
        return (BLACK,(90,90,90),0, (30,30,30,40)), (255,255,255,90), (0,0,0,18)
    return (WHITE,(235,235,235,235)), (255,255,255,70), (255,255,255,120)
def center(d, y, text, font, fill):
    w=d.textlength(text,font=font); d.text(((W-w)/2,y),text,font=font,fill=fill)
def btn(base, y, text, primary=True, font=None):
    bw,bh=800,112; x=(W-bw)//2
    p=C/("oobe-btn-primary-800x112.png" if primary else "oobe-btn-secondary-800x112.png")
    if p.exists():
        b=Image.open(p).convert("RGBA"); base.alpha_composite(b,(x,y))
    else:
        d=ImageDraw.Draw(base); d.rounded_rectangle([x,y,x+bw,y+bh],radius=56,fill=BLUE)
    f=font or F(en_path,42)
    d=ImageDraw.Draw(base); tw=d.textlength(text,font=f)
    d.text((x+(bw-tw)/2, y+28), text, font=f, fill=WHITE)
def card(base, x, y, w, h, fill, outline, radius=56):
    d=ImageDraw.Draw(base)
    d.rounded_rectangle([x,y,x+w,y+h],radius=radius,fill=fill,outline=outline,width=2)

# mock 1: welcome
base=bg("oobe-welcome-bg-two-b.png").copy(); d=ImageDraw.Draw(base)
L=luminance(base)
if L>140:
    tc=BLACK; sc=(90,90,90); card_fill=(0,0,0,0); card_outline=None
else:
    tc=WHITE; sc=(235,235,235,235); card_fill=(255,255,255,0); card_outline=None
lg=C/"oobe-logo-harmonyos.png"
if lg.exists() and L<=140:
    l=Image.open(lg).convert("RGBA"); base.alpha_composite(l,((W-l.width)//2,300))
elif (A/"reference/h7-huawei-wordmark.png").exists() and L>140:
    l=Image.open(A/"reference/h7-huawei-wordmark.png").convert("RGBA")
    ratio=700/l.width; l=l.resize((700,int(l.height*ratio)),Image.LANCZOS)
    base.alpha_composite(l,((W-l.width)//2,330))
center(d,520,"Welcome",F(en_path,68),tc)
center(d,630,"HarmonyOS 7",F(en_path,38),sc)
center(d,760,"Set up your new device in a few steps",F(en_path,36),sc)
btn(base,H-330,"Continue")
base.convert("RGB").save(M/"oobe-mock-01-welcome-1600x2560.png")

# mock 2: language
base=bg("oobe-ball-bg.png").copy(); d=ImageDraw.Draw(base)
L=luminance(base)
tc=BLACK if L>140 else WHITE; sc=(90,90,90) if L>140 else (235,235,235,235)
center(d,220,"Select language",F(en_path,64),tc)
center(d,330,"Choose the language for your device",F(en_path,34),sc)
items=[("English (United States)",en_path),("绠€浣撲腑鏂?,zh_path),("鏃ユ湰瑾?,zh_path),("Espa帽ol",en_path)]
y=520
for i,(it,fp) in enumerate(items):
    cfill=(0,0,0,20) if L>140 else (255,255,255,70)
    coutline=(0,0,0,40) if L>140 else (255,255,255,120)
    card(base,(W-720)//2,y,720,160,cfill,coutline)
    f=F(fp,40); tw=d.textlength(it,font=f)
    d.text(((W-tw)/2,y+52),it,font=f,fill=tc)
    if i==0:
        d.ellipse([(W+720)//2-70,y+72,(W+720)//2-34,y+108],fill=BLUE)
    y+=190
btn(base,H-330,"Next")
base.convert("RGB").save(M/"oobe-mock-02-language-1600x2560.png")

# mock 3: quick setup / WLAN
base=bg("oobe-ball-bg.png").copy(); d=ImageDraw.Draw(base)
L=luminance(base); tc=BLACK if L>140 else WHITE; sc=(90,90,90) if L>140 else (235,235,235,235)
center(d,240,"Quick setup",F(en_path,64),tc)
center(d,350,"Connect to a Wi-Fi network to continue",F(en_path,34),sc)
for i,t in enumerate(["HUAWEI-5G","Home_2.4G","Guest"]):
    cfill=(0,0,0,20) if L>140 else (255,255,255,70)
    card(base,(W-720)//2,540+i*190,720,160,cfill,(0,0,0,40) if L>140 else (255,255,255,120))
    f=F(en_path,40); d.text(((W-d.textlength(t,font=f))//2,592+i*190),t,font=f,fill=tc)
btn(base,H-330,"Connect")
base.convert("RGB").save(M/"oobe-mock-03-quicksetup-1600x2560.png")

# mock 4: privacy / basic services
base=bg("oobe-ball-bg.png").copy(); d=ImageDraw.Draw(base)
L=luminance(base); tc=BLACK if L>140 else WHITE; sc=(90,90,90) if L>140 else (235,235,235,235)
center(d,220,"Before you start",F(en_path,60),tc)
center(d,330,"Read and agree to the terms below",F(en_path,34),sc)
items=[("HarmonyOS Privacy Statement",True),("User Agreement",True),("Basic services",True)]
y=500
for t,chk in items:
    cfill=(0,0,0,16) if L>140 else (255,255,255,70)
    card(base,(W-720)//2,y,720,160,cfill,(0,0,0,40) if L>140 else (255,255,255,120))
    x0=(W-720)//2+40
    d.rectangle([x0,y+58,x0+44,y+102],outline=tc,width=3)
    if chk: d.line([x0+8,y+82,x0+22,y+96,x0+40,y+62],fill=BLUE,width=6)
    d.text((x0+120,y+55),t,font=F(en_path,34),fill=tc)
    y+=170
btn(base,H-330,"Agree and continue")
base.convert("RGB").save(M/"oobe-mock-04-privacy-1600x2560.png")

# mock 5: setting up
base=bg("oobe-enter-home-b.png").copy(); d=ImageDraw.Draw(base)
L=luminance(base); tc=BLACK if L>140 else WHITE; sc=(90,90,90) if L>140 else (235,235,235,235)
center(d,300,"Setting up your device",F(en_path,60),tc)
center(d,420,"This may take a few minutes",F(en_path,34),sc)
d.arc([(W//2)-80,720,(W//2)+80,880],0,300,fill=BLUE,width=12)
base.convert("RGB").save(M/"oobe-mock-05-settingup-1600x2560.png")
print("mocks v2 written")
PY
ls -la "$A/mocks"


#!/bin/bash
set -u
SYS=/var/tmp/w10sys/system
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui
X=$OUT/extract/HwStartupGuide/full
RAW=$OUT/raw
A=$OUT/assets
mkdir -p "$RAW" "$A"/{images/original,images/png,videos,frames,configs,legal,strings,reference}
LOG=$OUT/raw/build-assets.log
: > "$LOG"
exec > >(tee -a "$LOG") 2>&1

echo "=== [1] video specs ==="
: > "$RAW/video-specs.txt"
for v in "$X/resources/rawfile"/*.mp4 "$SYS/variant/tablet/base/etc/oobe/resource/video"/*.mp4; do
  [ -f "$v" ] || continue
  echo "--- $(basename "$v")" >> "$RAW/video-specs.txt"
  ffprobe -v error -select_streams v:0 -show_entries stream=width,height,r_frame_rate,duration,nb_frames \
    -of default=nw=1 "$v" >> "$RAW/video-specs.txt" 2>&1
done
cat "$RAW/video-specs.txt"

echo
echo "=== [2] extract frames from OOBE videos ==="
extract_frames() {
  local v="$1" name="$2"
  local dur
  dur=$(ffprobe -v error -show_entries format=duration -of default=nw=1:nk=1 "$v" 2>/dev/null || echo 2)
  echo "  $name (dur=$dur)"
  for t in 0.2 1.0 2.0 3.0; do
    ffmpeg -hide_banner -loglevel error -ss "$t" -i "$v" -frames:v 1 -y "$A/frames/${name}-t${t}.png" 2>/dev/null || true
  done
  # last frame
  local last
  last=$(python3 -c "print(max(0.0,float('$dur')-0.15))" 2>/dev/null || echo 0)
  ffmpeg -hide_banner -loglevel error -ss "$last" -i "$v" -frames:v 1 -y "$A/frames/${name}-last.png" 2>/dev/null || true
}
for v in "$X/resources/rawfile"/*.mp4; do
  [ -f "$v" ] || continue
  extract_frames "$v" "$(basename "$v" .mp4)"
done
for v in "$SYS/variant/tablet/base/etc/oobe/resource/video"/*.mp4; do
  [ -f "$v" ] || continue
  extract_frames "$v" "oobe-$(basename "$v" .mp4)"
done
ls -la "$A/frames" | head -40

echo
echo "=== [3] copy original image assets + rasterize SVG with ffmpeg/librsvg ==="
python3 - <<'PY'
import shutil, subprocess
from pathlib import Path
root=Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui")
media=root/"extract/HwStartupGuide/full/resources/base/media"
rawfile=root/"extract/HwStartupGuide/full/resources/rawfile"
orig=root/"assets/images/original"; png=root/"assets/images/png"
orig.mkdir(parents=True,exist_ok=True); png.mkdir(parents=True,exist_ok=True)
def flatten(name, base):
    try: rel=name.relative_to(base)
    except ValueError: rel=Path(name.name)
    return str(rel).replace('/','-')
count=0
for p in sorted(media.rglob('*')):
    if p.suffix.lower() not in ('.png','.jpg','.jpeg','.svg'): continue
    dst=orig/flatten(p,media)
    shutil.copy2(p,dst); count+=1
for p in sorted((rawfile/"html").rglob('*.svg')):
    dst=orig/('rawfile-'+flatten(p, rawfile))
    shutil.copy2(p,dst); count+=1
print("copied originals:",count)
# rasterize svg
ok=fail=0
for p in sorted(orig.glob('*.svg')):
    target=png/(p.stem+".png")
    cmd=["ffmpeg","-hide_banner","-loglevel","error","-i",str(p),"-frames:v","1","-y",str(target)]
    r=subprocess.run(cmd,capture_output=True)
    if r.returncode==0 and target.exists():
        ok+=1
    else:
        fail+=1
        print("svg fail:",p.name, r.stderr.decode()[:120])
print("svg rasterized ok=",ok,"fail=",fail)
PY
ls -la "$A/images/png" | head -45

echo
echo "=== [4] copy videos ==="
for v in "$X/resources/rawfile"/*.mp4; do cp -f "$v" "$A/videos/"; done
for v in "$SYS/variant/tablet/base/etc/oobe/resource/video"/*.mp4; do cp -f "$v" "$A/videos/oobe-$(basename "$v")"; done
ls -la "$A/videos"

echo
echo "=== [5] copy configs / legal ==="
cp -f "$X/resources/rawfile"/*.json "$A/configs/" 2>/dev/null || true
cp -f "$X/resources/rawfile/common_config"/*.json "$A/configs/" 2>/dev/null || true
cp -f "$X/resources/rawfile/grs_config/router"/*.json "$A/configs/" 2>/dev/null || true
for lang in en-Latn-US zh-Hans; do
  for f in harmonyos_privacy_statement.html huawei_copyright.html; do
    cp -f "$X/resources/rawfile/html/endUserSoftwareLicense/$lang/$f" "$A/legal/${lang}-$f" 2>/dev/null || true
  done
done
cp -f "$X/resources/rawfile/html/endUserSoftwareLicense/config/"*.svg "$A/legal/" 2>/dev/null || true
cp -f "$X/resources.base/profile/main_pages.json" "$A/configs/" 2>/dev/null || true
ls -la "$A/configs" "$A/legal" 2>/dev/null | head -40

echo
echo "=== [6] English UI strings ==="
python3 - <<'PY'
import re
from pathlib import Path
root=Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui")
src=root/"raw/resources-index-strings.txt"
lines=[l.rstrip('\n') for l in src.read_text(errors='replace').splitlines()]
keys=set(); values=[]
for s in lines:
    s=s.strip()
    if not s: continue
    if re.fullmatch(r'[a-z][a-z0-9_]+', s): keys.add(s)
for s in lines:
    s=s.strip()
    if len(s)<3 or s in keys: continue
    if re.search(r'(resources/|\.(png|svg|jpg|mp4|json|js|html|css|ttf|abc))', s): continue
    if re.fullmatch(r'[A-Z_]+', s): continue
    if not re.search(r'[A-Za-z]', s): continue
    values.append(s)
seen=set(); out=[]
for v in values:
    if v not in seen:
        seen.add(v); out.append(v)
(root/"assets/strings/ui-strings-en.txt").write_text('\n'.join(out), encoding='utf-8')
print("english candidate strings:", len(out))
PY
head -80 "$A/strings/ui-strings-en.txt"

echo
echo "=== [7] CJK strings scan ==="
python3 - "$OUT" <<'PY'
import re, sys
from pathlib import Path
root=Path(sys.argv[1])
base=root/"extract/HwStartupGuide/full"
files=[base/'resources.index', base/'ets/modules.abc']
files += list((base/'resources/rawfile').rglob('*.json'))
files += list((base/'resources/rawfile').rglob('*.html'))
seen=set(); out=[]
pat_utf8=re.compile(rb'(?:[\xe4-\xe9][\x80-\xbf]{2}){2,}')
for f in files:
    if not f.is_file(): continue
    data=f.read_bytes()
    for m in pat_utf8.finditer(data):
        try: s=m.group().decode('utf-8')
        except: continue
        s2=re.sub(r'[\x00-\x1f]+',' ',s).strip()
        if len(s2)>=2 and re.search(r'[\u4e00-\u9fff]', s2) and s2 not in seen:
            seen.add(s2); out.append(s2)
(root/"assets/strings/ui-strings-zh.txt").write_text('\n'.join(out), encoding='utf-8')
print("cjk strings:", len(out))
PY
head -80 "$A/strings/ui-strings-zh.txt"

echo
echo "=== [8] copy splash reference assets (other line) ==="
REF=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback/assets
for f in splash-h7-1600x2560.png h7-boot-final-card.png h7-huawei-wordmark.png huawei_240.png fig_logo_1.png fig_logo_2.png fig_logo_3.png final_frame.png; do
  [ -f "$REF/$f" ] && cp -f "$REF/$f" "$A/reference/" && echo "  copied $f"
done
ls -la "$A/reference"

echo
echo "=== [9] sample colors from frames ==="
python3 - "$OUT" <<'PY'
import json, sys
from pathlib import Path
from PIL import Image
root=Path(sys.argv[1]); frames=root/"assets/frames"
res={}
for p in sorted(frames.glob('*.png')):
    try:
        im=Image.open(p).convert('RGB')
    except Exception:
        continue
    im2=im.resize((64,64))
    q=im2.quantize(colors=6)
    pal=q.getpalette() or []
    counts=sorted(q.getcolors() or [], reverse=True)
    cols=[]
    for cnt,idx in counts[:6]:
        r,g,b=pal[idx*3:idx*3+3]
        cols.append({"hex":"#%02X%02X%02X"%(r,g,b),"pct":round(cnt/4096*100,1)})
    res[p.name]={"size":im.size,"colors":cols}
(root/"assets/colors-sampled.json").write_text(json.dumps(res,ensure_ascii=False,indent=1),encoding='utf-8')
print("color samples:", len(res))
PY

echo
echo "=== done; asset tree ==="
find "$A" -type f | wc -l
du -sh "$A"

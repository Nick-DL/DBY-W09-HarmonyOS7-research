#!/bin/bash
set -u
SYS=/var/tmp/w10sys/system
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui
X=$OUT/extract/HwStartupGuide/full
RAW=$OUT/raw
mkdir -p "$RAW" "$OUT/extract/configs"

CFG="$X/resources/rawfile"
for f in page_configs.json media_configs.json privacy_statement.json basic_service_statements.json \
         enhance_service_statements.json common_config/agreement_config_common.json \
         language_animation.json quick_setup_animate_pad.json set_language_animage.json \
         setting_up_system_animage.json connecting_to_network_animage.json; do
  src="$CFG/$f"
  [ -f "$src" ] || { echo "MISSING $f"; continue; }
  dst="$OUT/extract/configs/$(echo "$f" | tr '/' '_')"
  cp "$src" "$dst"
  echo "######## $f ($(stat -c%s "$src") B)"
  if head -c 60 "$src" | grep -q '{'; then
    python3 - "$src" <<'PY'
import json,sys
try:
    d=json.load(open(sys.argv[1],encoding='utf-8'))
except Exception as e:
    print('  json parse fail:', e); raise SystemExit
def walk(o, path='', depth=0):
    if depth>3: return
    if isinstance(o,dict):
        for k,v in o.items():
            if isinstance(v,(dict,list)):
                print('  '*depth+f'{k}:')
                walk(v,path+'/'+str(k),depth+1)
            else:
                s=str(v)
                print('  '*depth+f'{k} = {s[:160]}')
    elif isinstance(o,list):
        for i,v in enumerate(o[:12]):
            if isinstance(v,(dict,list)):
                print('  '*depth+f'[{i}]:')
                walk(v,path+f'[{i}]',depth+1)
            else:
                print('  '*depth+f'[{i}] = {str(v)[:160]}')
walk(d)
PY
  else
    head -c 500 "$src"; echo
  fi
  echo
done

echo "=== Chinese (CJK) strings scan in HAP payloads ==="
python3 - <<'PY' | tee "$RAW/cjk-strings.txt"
import re
from pathlib import Path
base=Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui/extract/HwStartupGuide/full")
files=[base/'resources.index', base/'ets/modules.abc']
files += list((base/'resources/rawfile').rglob('*.json'))
pat_utf8=re.compile(rb'(?:[\xe4-\xe9][\x80-\xbf]{2}){2,}')
pat_utf16=re.compile(rb'(?:[\x00-\xff][\x4e-\x9f]){2,}')
seen=set()
for f in files:
    if not f.is_file(): continue
    data=f.read_bytes()
    out=[]
    for m in pat_utf8.finditer(data):
        try: s=m.group().decode('utf-8')
        except: continue
        if len(s)>=2: out.append(s)
    for m in pat_utf16.finditer(data):
        try: s=m.group().decode('utf-16-le','ignore')
        except: continue
        if re.search(r'[\u4e00-\u9fff]{2,}', s): out.append(s)
    uniq=[]
    for s in out:
        s2=re.sub(r'[\x00-\x1f]+',' ',s).strip()
        if len(s2)>=2 and s2 not in seen and re.search(r'[\u4e00-\u9fff]', s2):
            seen.add(s2); uniq.append(s2)
    if uniq:
        print(f'--- {f.relative_to(base)} ({len(uniq)})')
        for s in uniq[:400]: print('   ', s[:200])
PY
echo
echo "=== videos (ffprobe) ==="
for v in "$CFG"/*.mp4 "$SYS/variant/tablet/base/etc/oobe/resource/video"/*.mp4; do
  [ -f "$v" ] || continue
  echo "--- $(basename "$v")"
  ffprobe -v error -select_streams v:0 -show_entries stream=width,height,r_frame_rate,duration,nb_frames -of default=nw=1 "$v" 2>/dev/null
done

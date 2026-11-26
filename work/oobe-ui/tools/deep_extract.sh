#!/bin/bash
set -u
SYS=/var/tmp/w10sys/system
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui
RAW=$OUT/raw
X=$OUT/extract/HwStartupGuide/full
mkdir -p "$RAW"

echo "=== OOBE config directories in system ==="
find "$SYS/variant" -maxdepth 6 -type d -iname '*oobe*' 2>/dev/null
for d in $(find "$SYS/variant" -maxdepth 6 -type d -iname '*oobe*' 2>/dev/null); do
  echo "--- $d"
  find "$d" -type f | head -30
  for f in $(find "$d" -type f | head -20); do
    echo "  --- $(basename "$f") $(stat -c%s "$f")"
    head -c 800 "$f"; echo
  done
done
echo
echo "=== other oobe/provision references in system (non-binary) ==="
grep -rIl -E 'hwstartupguide|oobe|setupwizard|provision' "$SYS/etc" "$SYS/variant" 2>/dev/null | head -20
echo

echo "=== fixed scan: all app HAPs module.json summaries ==="
: > "$RAW/all-apps-summary.txt"
TMP=$(mktemp)
for hap in "$SYS"/app/*/*.hap; do
  [ -f "$hap" ] || continue
  app=$(basename "$(dirname "$hap")")
  unzip -p "$hap" module.json 2>/dev/null > "$TMP" || continue
  [ -s "$TMP" ] || continue
  python3 - "$app" "$hap" "$TMP" <<'PY' >> "$RAW/all-apps-summary.txt"
import json,sys
app,hap,path=sys.argv[1],sys.argv[2],sys.argv[3]
try:
    m=json.load(open(path,encoding='utf-8',errors='replace'))
except Exception as e:
    print(f"{app}|PARSE_FAIL|{e.__class__.__name__}|{hap}"); raise SystemExit
a=m.get('app',{}); mod=m.get('module',{})
print(f"{app}|bundle={a.get('bundleName')}|main={mod.get('mainElement')}|pages={mod.get('pages')}|nAbs={len(mod.get('abilities',[]))}|abs={[x.get('name') for x in mod.get('abilities',[])][:5]}|nExt={len(mod.get('extensionAbilities',[]))}|ext={[x.get('name') for x in mod.get('extensionAbilities',[])][:8]}")
PY
done
rm -f "$TMP"
echo "lines: $(wc -l < "$RAW/all-apps-summary.txt")"
grep -aiE 'setup|wizard|oobe|provision|startup|activation|guide|welcome|first' "$RAW/all-apps-summary.txt" | head -30
echo
echo "=== HwStartupGuide rawfile inventory ==="
find "$X/resources/rawfile" -type f | sed "s#$X/##" | head -60
echo
echo "=== HwStartupGuide image dimensions ==="
python3 - <<'PY'
import os, struct
from pathlib import Path
base=Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui/extract/HwStartupGuide/full/resources")
def png_size(p):
    with open(p,'rb') as f:
        d=f.read(33)
    if d[:8]!=b'\x89PNG\r\n\x1a\n': return None
    w,h=struct.unpack('>II', d[16:24]); return w,h
def jpg_size(p):
    with open(p,'rb') as f:
        d=f.read()
    i=2
    while i+9 < len(d):
        if d[i]!=0xFF: i+=1; continue
        m=d[i+1]
        if m in (0xC0,0xC1,0xC2,0xC3):
            h,w=struct.unpack('>HH', d[i+5:i+9]); return w,h
        i+=2+struct.unpack('>H', d[i+2:i+4])[0]
    return None
for p in sorted(base.rglob('*')):
    if p.suffix.lower() in ('.png','.jpg','.jpeg'):
        s=png_size(p) if p.suffix.lower()=='.png' else jpg_size(p)
        print(p.relative_to(base), s)
PY
echo
echo "=== abc module prefixes (page/module names) ==="
strings -n 8 "$X/ets/modules.abc" | grep -aE '^Lcom\.huawei\.hmos\.hwstartupguide/[^@]+@' | sed -E 's#^Lcom\.huawei\.hmos\.hwstartupguide/([^@]+)@([^/;]+).*#\1@\2#' | sort -u | head -80
echo
echo "=== full string dump of resources.index (saved) ==="
strings -n 2 "$X/resources.index" > "$RAW/resources-index-strings.txt"
strings -n 2 -e l "$X/resources.index" > "$RAW/resources-index-strings-utf16le.txt"
wc -l "$RAW/resources-index-strings.txt" "$RAW/resources-index-strings-utf16le.txt"
echo "--- candidate UI text lines (ascii) ---"
grep -aE '^[A-Z][A-Za-z0-9 ,.:;!?'"'"'()\-/%°]{3,}$' "$RAW/resources-index-strings.txt" | grep -avE '\.(png|svg|jpg|json|js|html|css|ttf)|^[A-Z_]+$|resources|Restool|KEYS|IDSS' | head -120
echo "--- Chinese UI text lines ---"
for f in "$RAW/resources-index-strings.txt" "$RAW/resources-index-strings-utf16le.txt"; do
  echo "  [$f]"
  grep -aP '[\x{4e00}-\x{9fff}]' "$f" | head -40 || true
done
echo
echo "=== layout/color-related resource keys in index ==="
grep -aE '^[a-z][a-z0-9_]+$' "$RAW/resources-index-strings.txt" | grep -aE 'color|padding|margin|radius|font|size|background|width|height|logo|title|button|text|layout|page|top|bottom|left|right|spacing' | sort -u | head -120

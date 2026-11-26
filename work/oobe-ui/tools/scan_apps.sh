#!/bin/bash
set -u
SYS=/var/tmp/w10sys/system
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui
RAW=$OUT/raw
mkdir -p "$RAW"

echo "=== filename search in donor roots ==="
find /var/tmp/w10sys /var/tmp/w10mnt-sys_prod -maxdepth 6 \( -iname '*setup*' -o -iname '*oobe*' -o -iname '*startup*' -o -iname '*provision*' -o -iname '*wizard*' -o -iname '*activation*' \) 2>/dev/null | grep -v 'lib/' | head -40

echo
echo "=== scan all system/app HAP module.json (bundle/page/ability summary) ==="
: > "$RAW/all-apps-summary.txt"
for hap in "$SYS"/app/*/*.hap; do
  [ -f "$hap" ] || continue
  app=$(basename "$(dirname "$hap")")
  mj=$(unzip -p "$hap" module.json 2>/dev/null | head -c 200000)
  [ -n "$mj" ] || continue
  python3 - "$app" "$hap" <<'PY' >> "$RAW/all-apps-summary.txt"
import json,sys
app=sys.argv[1]; hap=sys.argv[2]
try:
    m=json.loads(sys.stdin.read())
except Exception:
    print(f"{app}|PARSE_FAIL|{hap}"); raise SystemExit
a=m.get('app',{}); mod=m.get('module',{})
print(f"{app}|bundle={a.get('bundleName')}|main={mod.get('mainElement')}|pages={mod.get('pages')}|nAbilities={len(mod.get('abilities',[]))}|abilities={[x.get('name') for x in mod.get('abilities',[])][:6]}|nExt={len(mod.get('extensionAbilities',[]))}|ext={[x.get('name') for x in mod.get('extensionAbilities',[])][:8]}")
PY
done
echo "lines: $(wc -l < "$RAW/all-apps-summary.txt")"
echo
echo "--- keyword matches in app summary ---"
grep -aiE 'setup|wizard|oobe|provision|startup|activation|welcome' "$RAW/all-apps-summary.txt" | head -30
echo
echo "--- apps with many pages (>10) ---"
grep -aE 'pages=' "$RAW/all-apps-summary.txt" | grep -aE '\$profile' | head -40

echo
echo "=== HwStartupGuide configuration.json / profiles ==="
X="$OUT/extract/HwStartupGuide/full"
find "$X/resources/base/profile" -type f -exec sh -c 'echo "--- $1"; head -c 2000 "$1"; echo' _ {} \; 2>/dev/null | head -120
echo
echo "=== strings in HwStartupGuide resources.index (ascii) sample ==="
strings -n 4 "$X/resources.index" | head -120
echo
echo "=== Chinese strings in resources.index (utf8 heuristic) ==="
grep -aoE '[\x{4e00}-\x{9fff}]{2,}' "$X/resources.index" 2>/dev/null | head -60 || true
echo
echo "=== Chinese strings in modules.abc (utf8 heuristic) ==="
grep -aoE '[\x{4e00}-\x{9fff}]{2,}' "$X/ets/modules.abc" 2>/dev/null | head -60 || true
echo
echo "=== English OOBE keywords in resources.index/abc ==="
for f in "$X/resources.index" "$X/ets/modules.abc"; do
  echo "--- $(basename "$f")"
  strings -n 4 "$f" | grep -aiE 'welcome|setup|privacy|license|language|region|wifi|wi-fi|continue|skip|agree|terms|restart|reboot|update|guide|next|back|start|hello|hi |user' | head -80
done

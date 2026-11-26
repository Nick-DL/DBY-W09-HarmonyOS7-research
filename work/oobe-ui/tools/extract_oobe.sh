#!/bin/bash
set -u
SYS=/var/tmp/w10sys/system
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui
RAW=$OUT/raw
mkdir -p "$RAW" "$OUT/extract"

for app in HwStartupGuide AdminProvisioning MyHuaweiHmos; do
  D="$SYS/app/$app"
  [ -d "$D" ] || { echo "MISSING $D"; continue; }
  echo "######## $app"
  ls -la "$D"
  echo
  find "$D" -maxdepth 2 -type f | head -40
  echo
  echo "--- HAP hashes ---"
  find "$D" -maxdepth 1 -name '*.hap' -exec sha256sum {} \;
  echo
done

echo "=== module.json of HwStartupGuide HAP(s) ==="
rm -rf "$OUT/extract/HwStartupGuide"
mkdir -p "$OUT/extract/HwStartupGuide"
for h in "$SYS/app/HwStartupGuide"/*.hap; do
  [ -f "$h" ] || continue
  b=$(basename "$h")
  d="$OUT/extract/HwStartupGuide/$b.d"
  mkdir -p "$d"
  unzip -o -q "$h" 'module.json' 'pack.info' -d "$d" 2>/dev/null
  echo "#### $b"
  if [ -f "$d/module.json" ]; then
    python3 - "$d/module.json" <<'PY'
import json,sys
m=json.load(open(sys.argv[1],encoding='utf-8',errors='replace'))
app=m.get('app',{}); mod=m.get('module',{})
print(' bundleName=',app.get('bundleName'))
print(' versionName=',app.get('versionName'),' versionCode=',app.get('versionCode'))
print(' mainElement=',mod.get('mainElement'))
print(' type=',mod.get('type'),' deviceTypes=',mod.get('deviceTypes'))
print(' pages=',mod.get('pages'))
print(' abilities=',[(a.get('name'),a.get('srcEntry'),a.get('exported'),a.get('skills')) for a in mod.get('abilities',[])])
print(' extensionAbilities=',[(e.get('name'),e.get('type'),e.get('srcEntry')) for e in mod.get('extensionAbilities',[])])
print(' dependencies=',[d.get('moduleName') for d in (mod.get('dependencies') or [])])
print(' metadata=',[(x.get('name'),x.get('resource')) for x in (mod.get('metadata') or [])][:20])
PY
  else
    echo "  no module.json extracted"
  fi
  echo
done

#!/bin/bash
set -u
SYS=/var/tmp/w10sys/system
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/desktop-chain/raw
mkdir -p "$OUT"

echo "=== text configs mentioning launcher/sceneboard ==="
grep -rIl -i -E 'launcher|sceneboard' \
  "$SYS/etc" /var/tmp/w10mnt-sys_prod/etc /var/tmp/w10mnt-sys_prod/variant/hw_oem/WKI-W10/etc \
  /var/tmp/w10mnt-chip_prod/etc /var/tmp/w10mnt-vendor/etc 2>/dev/null | head -40

echo
echo "=== exact bootevent producer strings (launcher/wms/appfwk/lockscreen) ==="
for n in launcher.ready wms.ready appfwk.ready lockscreen.ready main.bundles.ready sceneboard.MainAbility; do
  echo "-- $n"
  grep -rIl "$n" "$SYS/bin" "$SYS/lib64" "$SYS/etc" 2>/dev/null | head -12
done

echo
echo "=== priv_app.bootevents search ==="
find /var/tmp/w10sys /var/tmp/w10mnt-vendor /var/tmp/w10mnt-chip_prod /var/tmp/w10mnt-sys_prod -name '*bootevent*' 2>/dev/null | head -20

echo
echo "=== install_list.json SceneBoard / launcher entries ==="
python3 - <<'EOF'
import json
p='/var/tmp/w10sys/system/etc/app/install_list.json'
try:
    d=json.load(open(p,encoding='utf-8',errors='replace'))
    entries = d.get('install_list', d) if isinstance(d,dict) else d
    for e in entries if isinstance(entries,list) else []:
        s=json.dumps(e,ensure_ascii=False)
        if any(k in s.lower() for k in ('sceneboard','launcher','systemui')):
            print(s[:500])
except Exception as e:
    print('ERR',e)
EOF

echo
echo "=== SceneBoard module.json: abilities/extensionAbilities/metadata keys ==="
rm -rf /tmp/sb && mkdir -p /tmp/sb
unzip -o -q /var/tmp/w10sys/system/app/SceneBoard/SceneBoard.hap 'module.json' 'pack.info' -d /tmp/sb 2>/dev/null || echo "unzip fail"
python3 - <<'EOF'
import json
try:
    d=json.load(open('/tmp/sb/module.json',encoding='utf-8',errors='replace'))
    app=d.get('app',{}); m=d.get('module',{})
    print('bundleName=',app.get('bundleName'))
    print('module keys=',list(m.keys()))
    print('mainElement=',m.get('mainElement'))
    print('entry abilities=',[a.get('name') for a in m.get('abilities',[])][:20])
    print('ability details:')
    for a in m.get('abilities',[])[:10]:
        print('  ',json.dumps({k:a.get(k) for k in ('name','srcEntry','exported','launchType','startWindow','skills')},ensure_ascii=False)[:400])
    print('extensionAbilities=',[e.get('name') for e in m.get('extensionAbilities',[])][:20])
    print('metadata names=',[x.get('name') for x in m.get('metadata',[])][:40])
    print('dependencies=',m.get('dependencies'))
    print('requestPermissions count=',len(m.get('requestPermissions',[])))
except Exception as e:
    print('ERR',e)
EOF

echo
echo "=== grep bootevent strings inside SceneBoard hap (abc) ==="
rm -rf /tmp/sbhap && mkdir -p /tmp/sbhap
unzip -o -q /var/tmp/w10sys/system/app/SceneBoard/SceneBoard.hap -d /tmp/sbhap 2>/dev/null || echo "unzip full fail"
grep -rIl -a 'bootevent' /tmp/sbhap 2>/dev/null | head -10
grep -rIoh -a -E 'bootevent\.[A-Za-z0-9_.\-]+' /tmp/sbhap 2>/dev/null | sort -u | head -30
echo
echo "=== SceneBoard hap top files ==="
ls /tmp/sbhap 2>/dev/null | head -20

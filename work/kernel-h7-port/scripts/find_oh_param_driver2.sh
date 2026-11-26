#!/bin/bash
# 1) Find param-related paths in the official OpenHarmony kernel repos.
# 2) Confirm which H7 donor binary contains /dev/__parameters__ and what ABI
#    constants (ioctls, structs) it uses.
set -u
OUT=/var/tmp/oh-param-src
mkdir -p "$OUT"
for repo in kernel_linux_5.10 kernel_linux_4.19; do
  echo "=== $repo tree ==="
  timeout 120 curl -s "https://gitee.com/api/v5/repos/openharmony/$repo/git/trees/master?recursive=1" \
    -o "$OUT/tree-$repo.json"
  ls -la "$OUT/tree-$repo.json"
  python3 - "$OUT/tree-$repo.json" <<'PYEOF'
import json, sys, re
p = sys.argv[1]
try:
    d = json.load(open(p))
except Exception as e:
    print('parse error', e); raise SystemExit
tree = d.get('tree', [])
print('entries:', len(tree), 'truncated:', d.get('truncated'))
hits = [t['path'] for t in tree
        if re.search(r'param', t['path'], re.I)
        and not re.search(r'(parameter|telemetry|thermal|param_|_param)', t['path'], re.I)]
print('param-like paths:', len(hits))
for h in hits[:40]:
    print('  ', h)
PYEOF
done

echo
echo '=== H7 binaries containing __parameters__ ==='
for f in /var/tmp/wki-probe/initbin \
         /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-selected/system_system_bin_init \
         /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/evidence/ramdisk/root/bin/init_early \
         /var/tmp/w10rd/bin/init_early; do
  [ -f "$f" ] || continue
  n=$(strings -a "$f" | grep -c '__parameters__')
  echo "$f : __parameters__=$n"
  strings -a "$f" | grep -E '__parameters__|param_service|PARAM_' | head -5
done
for f in /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-selected/*libbegetutil* \
         /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-selected/*libsystemparam*; do
  [ -f "$f" ] || continue
  echo "--- $(basename "$f") size=$(stat -c%s "$f")"
  strings -a "$f" | grep -E '__parameters__|param_service|PARAM_' | head -10
done

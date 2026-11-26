#!/bin/bash
# task-15 (updated): recovery-partition kernel channel takes priority.
# Verify the factory recovery.img, keep an untouched backup copy in the bundle,
# and rebuild the patched recovery image from that exact factory file.
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
CAND=$P/outputs/kernel-h7-port/kernel-candidate
WORK=$P/work/kernel-gap/kernel-candidate
FW=/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images
STOCK_REC=$FW/recovery.img
STOCK_REC_BACKUP=$P/outputs/flash-readiness/backup/recovery.live.img
mkdir -p "$CAND/stock" "$WORK/reports" "$WORK/logs"

echo "=== 1) factory recovery.img facts ==="
ls -la "$STOCK_REC" "$STOCK_REC_BACKUP"
sha256sum "$STOCK_REC" "$STOCK_REC_BACKUP"
python3 - "$STOCK_REC" "$STOCK_REC_BACKUP" <<'PY'
import hashlib, sys
a, b = (open(x, 'rb').read() for x in sys.argv[1:3])
print('factory recovery == live backup:', a == b, 'size:', len(a))
PY

echo "=== 2) preserved factory copy in bundle (read-only source; never overwritten) ==="
if [ ! -f "$CAND/stock/recovery-factory.img" ]; then
  cp -f "$STOCK_REC" "$CAND/stock/recovery-factory.img"
fi
sha256sum "$CAND/stock/recovery-factory.img"
cmp "$CAND/stock/recovery-factory.img" "$STOCK_REC" && echo "factory copy verified identical"

echo "=== 3) rebuild patched recovery.img from the FACTORY file ==="
python3 "$WORK/scripts/build_boot_candidate.py" \
  --stock "$STOCK_REC" --kernel "$CAND/artifacts/Image.gz" \
  --out "$CAND/recovery-patched-kernel.img" \
  --report "$CAND/reports/recovery-patched-build.json" | tail -30
cp -f "$CAND/reports/recovery-patched-build.json" "$WORK/reports/"

echo "=== 4) parse / verify patched recovery ==="
python3 "$CAND/scripts/parse_boot_image.py" "$CAND/recovery-patched-kernel.img" > "$WORK/reports/recovery-patched-parse.txt"
cp -f /tmp/boot-parse-last.json "$WORK/reports/recovery-patched-parse.json" 2>/dev/null || true
python3 - "$CAND/recovery-patched-kernel.img" "$STOCK_REC" <<'PY'
import hashlib, struct, sys
from pathlib import Path
patched = Path(sys.argv[1]).read_bytes()
stock = Path(sys.argv[2]).read_bytes()
assert patched[:8] == b'ANDROID!' and stock[:8] == b'ANDROID!'
p = struct.unpack_from('<10I', patched, 8)
s = struct.unpack_from('<10I', stock, 8)
page = p[7]
koff = page
r_off_new = page + (p[0] + page - 1) // page * page
r_off_old = page + (s[0] + page - 1) // page * page
print('kernel gzip magic:', patched[koff:koff+2].hex(), '(1f8b expected)')
print('kernel_size: stock', s[0], '-> patched', p[0])
print('kernel sha256 (patched):', hashlib.sha256(patched[koff:koff+p[0]]).hexdigest())
print('img.gz sha256:', hashlib.sha256(Path(sys.argv[1]).open('rb').read()[koff:koff+p[0]]).hexdigest())
print('ramdisk_off: stock', r_off_old, '-> patched(header-implied)', r_off_new)
print('ramdisk sha256 patched @implied offset:', hashlib.sha256(patched[r_off_new:r_off_new+p[2]]).hexdigest())
print('ramdisk sha256 stock:', hashlib.sha256(stock[r_off_old:r_off_old+s[2]]).hexdigest())
print('page_size:', page, 'header_version:', p[8])
print('cmdline identical:', patched[64:576] == stock[64:576])
print('tail fixed offset:', r_off_old + ((s[2]+page-1)//page*page), 'tail identical:',
      patched[r_off_old + ((s[2]+page-1)//page*page):] == stock[r_off_old + ((s[2]+page-1)//page*page):])
print('patched sha256:', hashlib.sha256(patched).hexdigest(), 'size:', len(patched))
print('AVB footer identical:', patched[-64:] == stock[-64:])
PY

echo "=== 5) update manifest / SHA256SUMS (recovery-first) ==="
python3 - <<PY
import hashlib, json
from pathlib import Path
cand = Path('$CAND')
rows = {}
for f in sorted(cand.rglob('*')):
    if f.is_file() and f.name not in ('SHA256SUMS', 'manifest.json'):
        rows[str(f.relative_to(cand))] = {'size': f.stat().st_size,
                                          'sha256': hashlib.sha256(f.read_bytes()).hexdigest()}
(cand / 'SHA256SUMS').write_text(''.join(f"{v['sha256']}  {k}\n" for k, v in rows.items()))
def h(key):
    return rows.get(key, {})
manifest = {
  'task': 'task-15 recovery-channel kernel patched image (priority) + boot.img backup plan',
  'note': 'offline build only; no device flash/reboot performed; flashing will be done by Lead after explicit user authorization',
  'channel_priority': ['recovery (recovery.img kernel segment) - RECOMMENDED, boot untouched',
                       'boot (boot.img kernel segment) - backup option, same patched kernel'],
  'kernel_image': h('artifacts/Image.gz'),
  'recovery_patched': {'file': 'recovery-patched-kernel.img', **h('recovery-patched-kernel.img')},
  'boot_candidate': {'file': 'boot-candidate.img', **h('boot-candidate.img')},
  'factory_recovery': {'file': 'stock/recovery-factory.img',
                       'source': '/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/recovery.img',
                       **h('stock/recovery-factory.img')},
  'factory_boot': {'path': 'outputs/baseline-20261107/boot.img', 'size': 100663296,
                   'sha256': '678e06c999c95590cd1aaca4ff0760e75a08d671b40afe9dce23e482ad9e6163'},
  'stock_recovery_live_backup': {'path': 'outputs/flash-readiness/backup/recovery.live.img',
                                 'size': 100663296,
                                 'sha256': '956417584d2deb409761316f262732859e356a15cb5fe85436df3d5f141c5548'},
}
(cand / 'manifest.json').write_text(json.dumps(manifest, indent=1))
print(json.dumps(manifest, indent=1))
PY
echo "=== done ==="
sha256sum "$CAND/recovery-patched-kernel.img" "$CAND/boot-candidate.img" "$CAND/artifacts/Image.gz"

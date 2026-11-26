#!/bin/bash
# Finalize deliverable dirs: clean superseded intermediate JSONs, dump human-readable DTS,
# verify artifact hashes, gather the numbers quoted in the report.
set -eu
PROJ=${PROJ:-/mnt/d/MatePad11/HarmonyOS7-DBY-W09}
OUT=$PROJ/outputs/dt-analysis
K=/var/tmp/matepad11-kernel4-reference
EXT=$OUT/extracted
BUILD=/var/tmp/matepad11-dt-build/dtb
DTCDUMP=${DTCDUMP:-$(command -v dtc)}

echo "=== clean superseded intermediates ==="
rm -f "$OUT"/build-vs-shipped.json "$OUT"/base-overlay-merge.json "$OUT"/live-vs-merged.json
rm -f "$OUT"/artifacts/*noat* "$OUT"/artifacts/SHA256SUMS.txt
mkdir -p "$OUT/dts"
echo "=== dump DTS for human review ==="
$DTCDUMP -I dtb -O dts -o "$OUT/dts/kona-v2.1.compiled.dts" "$BUILD/kona-v2.1.dtb" 2>/dev/null || true
$DTCDUMP -I dtb -O dts -o "$OUT/dts/DBY_W09_VD.compiled.dtbo.dts" "$BUILD/DBY_W09_VD_overlay.dtbo" 2>/dev/null || true
$DTCDUMP -I dtb -O dts -o "$OUT/dts/dtbo-entry02.shipped.dts" "$EXT/dtbo/entry02.dtb" 2>/dev/null || true
$DTCDUMP -I dtb -O dts -o "$OUT/dts/boot-appended-fdt0.base.dts" "$EXT/boot/appended_fdt0.dtb" 2>/dev/null || true
$DTCDUMP -I dtb -O dts -o "$OUT/dts/boot-appended-fdt3.mp_data.dts" "$EXT/boot/appended_fdt3.dtb" 2>/dev/null || true
ls -la "$OUT/dts"

echo "=== refresh artifact SHA256SUMS ==="
cp -f "$BUILD"/*.dtb "$BUILD"/*.dtbo "$OUT/artifacts"/
( cd "$OUT/artifacts" && sha256sum *.dtb *.dtbo > SHA256SUMS.txt && cat SHA256SUMS.txt )

echo "=== final numbers ==="
python3 - <<'PY'
import json, pathlib
out = pathlib.Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/dt-analysis')
fc = json.loads((out / 'final-comparison.json').read_text())
print('self_vs_shipped changed:', len(fc['self_vs_shipped_merge']['changed']),
      fc['self_vs_shipped_merge']['changed'])
print('self_vs_live changed count:', len(fc['self_vs_live']['changed']))
print('self_vs_live non-meta changed:',
      [p for p in fc['self_vs_live']['changed']
       if not p.startswith(('/__symbols__', '/firmware/android/fstab', '/chosen', '/memory'))])
print('artifacts:', len(fc['artifacts']))
PY

echo "=== CONFIG_OF_OVERLAY / APPENDED DTB in running config ==="
grep -E "CONFIG_OF_OVERLAY|CONFIG_OF_UNITTEST|CONFIG_BUILD_ARM64_APPENDED|CONFIG_BUILD_ARM64_DT_OVERLAY" \
     "$PROJ/outputs/baseline-20261107/kernel.config" || true
echo "=== DT block layout check ==="
python3 - <<'PY'
import json, pathlib
out = pathlib.Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/dt-analysis')
f = json.loads((out / 'dt-facts.json').read_text())
b = f['boot']
print('boot sections_end', b['sections_end'], 'orig', b['avb']['original_image_size'],
      'dt_block_size', b['avb']['original_image_size'] - b['sections_end'])
print('dt block hashes:', [a['sha256'][:16] for a in b['appended_fdts']])
print('4.3 fw sections_end', f['boot_4_3_package']['sections_end'],
      'orig', f['boot_4_3_package']['avb']['original_image_size'],
      'dt_block_size', f['boot_4_3_package']['avb']['original_image_size'] - f['boot_4_3_package']['sections_end'])
print('4.3 fw dt hashes:', [a['sha256'][:16] for a in f['boot_4_3_package']['appended_fdts']])
print('dtbo total_size', f['dtbo']['header']['total_size'], 'entries_sum+320',
      f['dtbo']['declared_total_vs_sum']['header_plus_entries_sum'])
PY
echo "=== outputs tree ==="
find "$OUT" -maxdepth 2 -type f | sort | sed 's|.*/outputs/dt-analysis/||'

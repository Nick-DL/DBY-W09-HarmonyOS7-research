#!/bin/bash
# Finalize task-7 deliverables: save param evidence log, sync scripts, update
# manifest with the new patch set and task-7 conclusions.
set -u
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
W=$ROOT/work/kernel-h7-port
DEST=$ROOT/outputs/kernel-h7-port
mkdir -p "$W/logs"
echo '=== rerun official-kernel param search, capture evidence log ==='
bash "$W/scripts/walk_oh_kernel_tree.sh" > "$W/logs/param-oh-kernel-tree-walk.txt" 2>&1
bash "$W/scripts/find_oh_param_driver2.sh" >> "$W/logs/param-oh-kernel-tree-walk.txt" 2>&1 || true
{
  echo '=== DBY source param remnants ==='
  grep -rn '__parameters__\|InitParamWorkSpace' /var/tmp/matepad11-kernel4-reference/drivers /var/tmp/matepad11-kernel4-reference/include 2>/dev/null | grep -v getparam_ioctl | head
  echo '=== fs/hmfs wiring before/after ==='
  grep -n 'hmfs' /var/tmp/matepad11-kernel4-reference/fs/Kconfig /var/tmp/matepad11-kernel4-reference/fs/Makefile || echo '(no hmfs hooks in pristine DBY source)'
  echo '=== H7 init param xref (summary) ==='
  echo '/system/bin/init .rodata 0x1a7dc = /dev/__parameters__/'
  echo '.text 0x7fae8-0x7faf4 CheckAndCreateDir(); .text 0x7fb2c InitParamWorkSpace@plt onlyRead=0'
} >> "$W/logs/param-oh-kernel-tree-walk.txt"
cp -f "$W/logs/param-oh-kernel-tree-walk.txt" "$DEST/" 2>/dev/null

echo '=== sync scripts and patches to outputs ==='
cp -f "$W"/patches/* "$DEST/patches/" 2>/dev/null
cp -f "$W"/scripts/*.sh "$W"/scripts/*.py "$DEST/scripts/" 2>/dev/null
cp -f "$W/logs/hmfs-feasibility.log" "$DEST/" 2>/dev/null

echo '=== update manifest.json with task-7 fields ==='
python3 - "$DEST" "$W" <<'PYEOF'
import hashlib, json, sys
from pathlib import Path
dest = Path(sys.argv[1]); work = Path(sys.argv[2])
m = json.loads((dest / 'manifest.json').read_text())
m['task7'] = {
    'param_driver': {
        'conclusion': 'no OpenHarmony param kernel driver exists; /dev/__parameters__ is a userspace tmpfs directory; no kernel patch added',
        'evidence_log': 'param-oh-kernel-tree-walk.txt',
        'kernel_changes': [],
    },
    'hmfs': {
        'conclusion': 'fs/hmfs not wired in DBY 4.0 source; enabling requires MAS_BLK/MAS_UNISTORE_PRESERVE chain which fails to compile (6 errors) in public source; wiring-only patch 0006 added, CONFIG_HMFS_FS stays off',
        'evidence_log': 'hmfs-feasibility.log',
        'patch': '0006-fs-hmfs-wiring-4.19.157.patch',
        'build_exit_code': 2,
    },
    'dma_heap': {
        'conclusion': 'plan only this cycle; recommend 5.6+ dma-buf heaps minimal backport (system/system-uncached) over ION shim',
        'implemented': False,
    },
    'rebuild': {
        'image_gz_sha256_unchanged_vs_previous': True,
        'kernel_config_sha256': hashlib.sha256((dest / 'kernel.config').read_bytes()).hexdigest(),
        'note': 'kernel runtime bytes identical; only kernel.config grew the (disabled) HMFS Kconfig entries',
    },
}
# patch set hashes
patches = []
for p in sorted((dest / 'patches').glob('*.patch')):
    patches.append({'file': p.name, 'bytes': p.stat().st_size,
                    'sha256': hashlib.sha256(p.read_bytes()).hexdigest()})
m['patch_set'] = patches
m['task7_updated_at'] = '2026-11-08'
(dest / 'manifest.json').write_text(json.dumps(m, indent=1, sort_keys=True) + '\n')
print('manifest.json updated')
PYEOF
echo '=== outputs listing ==='
ls -la "$DEST" | head -30

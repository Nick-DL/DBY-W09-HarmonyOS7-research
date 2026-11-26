#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/desktop-chain
python3 "$D/tools/chain_queries.py" > "$D/raw/chain-queries-console.txt" 2>&1
echo "=== grep: start of key services ==="
grep -n -E 'start (foundation|render_service|samgr|appspawn|bootanimation|multimodalinput|hdf_devmgr|hdf_devhost|composer_host|allocator_host|window|launcher|sceneboard|hilogd|access_token|sa_main)' "$D/raw/chain-queries-console.txt" | head -80
echo
echo "=== jobs from system/etc/init.cfg ==="
grep -n 'file=init.cfg' "$D/raw/chain-queries-console.txt" | head -30
echo
echo "=== section: PARAM OPS (first 160 lines) ==="
sed -n '/PARAM OPS/,$p' "$D/raw/chain-queries-console.txt" | head -160

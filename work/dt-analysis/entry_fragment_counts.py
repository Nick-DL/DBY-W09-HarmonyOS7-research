#!/usr/bin/env python3
"""Cleanup + per-entry fragment counts for the report."""
import pathlib, sys, json
ROOT = pathlib.Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09')
EXT = ROOT / 'outputs/dt-analysis/extracted'
sys.path.insert(0, str(ROOT / 'work/dt-analysis'))
import analyze_images as ai  # noqa: E402

for e in range(9):
    t = ai.parse_fdt((EXT / 'dtbo' / ('entry%02d.dtb' % e)).read_bytes(), 0)
    kids = [c['name'] for c in t['tree']['children']]
    frags = [k for k in kids if k.startswith('fragment@')]
    print('entry%02d fragments=%d children_total=%d' % (e, len(frags), len(kids)))

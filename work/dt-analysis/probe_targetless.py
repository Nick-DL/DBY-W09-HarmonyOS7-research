#!/usr/bin/env python3
import pathlib, sys, json
ROOT = pathlib.Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09')
sys.path.insert(0, str(ROOT / 'work/dt-analysis'))
import analyze_images as ai  # noqa: E402


def show(n, depth=0, maxdepth=4):
    print('  ' * depth + n['name'], '| props:', sorted(n['props'])[:8],
          ('...' if len(n['props']) > 8 else ''))
    if depth >= maxdepth:
        return
    for c in n['children'][:6]:
        show(c, depth + 1, maxdepth)


for label, p in (('compiled', pathlib.Path('/var/tmp/matepad11-dt-build/dtb/DBY_W09_VD_overlay.dtbo')),
                 ('shipped', ROOT / 'outputs/dt-analysis/extracted/dtbo/entry02.dtb')):
    t = ai.parse_fdt(p.read_bytes(), 0)
    print('\n=====', label, 'root children:', len(t['tree']['children']))
    notarget = [c for c in t['tree']['children']
                if c['name'].startswith('fragment') and 'target' not in c['props'] and 'target-path' not in c['props']]
    print('root fragments without target:', len(notarget))
    for c in notarget[:3]:
        show(c)
    # local fixups children names
    lf = next((c for c in t['tree']['children'] if c['name'] == '__local_fixups__'), None)
    print('__local_fixups__ child fragments:', [c['name'] for c in lf['children']][:12] if lf else None)
    # check fixups entries for a targetless fragment
    fx = next((c for c in t['tree']['children'] if c['name'] == '__fixups__'), None)
    if fx and notarget:
        nm = notarget[0]['name']
        hits = {k: v for k, v in fx['props'].items() if ('/' + nm) in v.decode('latin1')}
        print('__fixups__ entries referencing', nm, ':', hits)

#!/usr/bin/env python3
"""Analyse overlay DTB internal structure: fragments, targets, fixups; find where the compiled and
shipped overlays actually differ."""
import sys
import pathlib
import json
ROOT = pathlib.Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09')
OUT = ROOT / 'outputs/dt-analysis'
EXT = OUT / 'extracted'
sys.path.insert(0, str(ROOT / 'work/dt-analysis'))
import analyze_images as ai  # noqa: E402


def load(p):
    return ai.parse_fdt(pathlib.Path(p).read_bytes(), 0)


def fixup_map(t):
    """Map (fragment_path, prop, offset) -> symbol name from __fixups__ props."""
    m = {}
    fx = next((c for c in t['tree']['children'] if c['name'] == '__fixups__'), None)
    if fx:
        for sym, v in fx['props'].items():
            for entry in v.split(b'\0'):
                if not entry:
                    continue
                s = entry.decode('utf-8', 'replace').split(':')
                if len(s) >= 2:
                    m[(s[0], s[1], int(s[2]) if len(s) > 2 else 0)] = sym
    return m


def fragments(t):
    out = []
    fmap = fixup_map(t)
    for c in t['tree']['children']:
        if not c['name'].startswith('fragment'):
            continue
        tp = '/' + c['name']
        target = c['props'].get('target')
        tpath = c['props'].get('target-path')
        sym = fmap.get((tp, 'target', 0))
        ov = next((x for x in c['children'] if x['name'] == '__overlay__'), None)
        def count(n):
            return 1 + sum(count(x) for x in n['children'])
        out.append({'frag': c['name'], 'target_value': target.hex() if target else None,
                    'target_path': tpath.split(b'\0')[0].decode() if tpath else None,
                    'target_symbol': sym, 'overlay_nodes': count(ov) if ov else 0,
                    'overlay_props': len(ov['props']) if ov else 0,
                    'children': [x['name'] for x in (ov['children'] if ov else [])][:30]})
    return out


def count_region(t, name):
    node = next((c for c in t['tree']['children'] if c['name'] == name), None)
    if node is None:
        return None

    def cnt(n):
        return 1 + sum(cnt(x) for x in n['children'])
    return {'children': len(node['children']), 'props': len(node['props']), 'nodes': cnt(node)}


for label, path in (('shipped_entry02', EXT / 'dtbo/entry02.dtb'),
                    ('compiled_W09_VD', pathlib.Path('/var/tmp/matepad11-dt-build/dtb/DBY_W09_VD_overlay.dtbo'))):
    t = load(path)
    fs = fragments(t)
    print('\n=== %s (%s) ===' % (label, path))
    print('size', pathlib.Path(path).stat().st_size, 'nodes',
          ai.parse_fdt(pathlib.Path(path).read_bytes(), 0)['node_count'])
    for region in ('__symbols__', '__fixups__', '__local_fixups__'):
        print(' region %-18s %s' % (region, count_region(t, region)))
    print(' fragment count:', len(fs))
    print(' fragments without target symbol:', sum(1 for f in fs if not f['target_symbol'] and not f['target_path']))
    print(' first 8 fragments:', [(f['frag'], f['target_symbol'], f['overlay_nodes']) for f in fs[:8]])
    print(' last 5 fragments:', [(f['frag'], f['target_symbol'], f['overlay_nodes']) for f in fs[-5:]])
    tgts = [f['target_symbol'] or ('PATH:' + (f['target_path'] or '?')) for f in fs]
    print(' target list count:', len(tgts), 'unique:', len(set(tgts)))
    (OUT / ('fragments_%s.json' % label)).write_text(json.dumps({'frags': fs}, ensure_ascii=False, indent=1),
                                                     encoding='utf-8')
    # store target list for compare
    globals()['frags_' + label] = fs

shipped = globals()['frags_shipped_entry02']
compiled = globals()['frags_compiled_W09_VD']
st = [f['target_symbol'] or ('PATH:' + (f['target_path'] or '?')) for f in shipped]
ct = [f['target_symbol'] or ('PATH:' + (f['target_path'] or '?')) for f in compiled]
print('\n=== target sequence compare ===')
print('same target sequence:', st == ct)
print('only shipped targets:', [x for x in st if x not in ct][:20])
print('only compiled targets:', [x for x in ct if x not in st][:20])
# compare per-target overlay subtree signature: node names of first 30 children + counts
sig_s = {f['target_symbol']: (f['overlay_nodes'], f['overlay_props'], tuple(f['children'])) for f in shipped}
sig_c = {f['target_symbol']: (f['overlay_nodes'], f['overlay_props'], tuple(f['children'])) for f in compiled}
diff = [k for k in set(sig_s) & set(sig_c) if sig_s[k] != sig_c[k]]
print('targets with different overlay signature:', len(diff), diff[:20])

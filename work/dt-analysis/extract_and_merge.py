#!/usr/bin/env python3
"""Extract boot.img appended DTBs, decode QCOM cells properly, and test overlay merge against live DT."""
import json
import pathlib
import struct
import subprocess
import sys

ROOT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '/mnt/d/MatePad11/HarmonyOS7-DBY-W09')
BASE = ROOT / 'outputs/baseline-20261107'
OUT = ROOT / 'outputs/dt-analysis'
EXT = OUT / 'extracted'
sys.path.insert(0, str(ROOT / 'work/dt-analysis'))
import analyze_images as ai  # noqa: E402

boot = (BASE / 'boot.img').read_bytes()
rep = json.loads((OUT / 'boot-dtbo-analysis.json').read_text(encoding='utf-8'))
bi = rep['images']['boot.img']
se = bi['sections_end']
footer_off = boot.rfind(b'AVBf')
orig = struct.unpack_from('>Q', boot, footer_off + 16)[0]
print('appended region: %d..%d (%d bytes)' % (se, orig, orig - se))

# extract appended FDTs
(osdir := EXT / 'boot').mkdir(parents=True, exist_ok=True)
region = boot[se:orig]
hits = ai.scan_fdt(region, 'appended')
bases = []
for i, h in enumerate(hits):
    raw = region[h['offset']:h['offset'] + h['totalsize']]
    p = osdir / ('appended_fdt%d.dtb' % i)
    p.write_bytes(raw)
    bases.append({'index': i, 'offset': se + h['offset'], 'size': len(raw), 'version': h['version'],
                  'model': h['model'], 'compatible': h['compatible'],
                  'root_props': h['root_props'],
                  'children_count': len(h['children'])})
    print('base%d @%d size=%d model=%r' % (i, se + h['offset'], len(raw), h['model']))
    info = ai.parse_fdt(raw, 0)
    props = info['tree']['props']
    for k in ('qcom,msm-id', 'qcom,board-id', 'qcom,pmic-id', 'qcom,board-name'):
        v = props.get(k)
        print('   %-14s %s  cells(BE)=%s' % (k, v.hex() if v else None,
                                             list(struct.unpack('>%dI' % (len(v) // 4), v)) if v else None))
    print('   has __symbols__:', '__symbols__' in [c['name'] for c in info['tree']['children']],
          ' root props:', sorted(props)[:14])

# dtbo entries meta from earlier json
drep = rep['images']['dtbo.img']
print('\n--- dtbo entries (from boot-dtbo-analysis.json) ---')
for e in drep['entries']:
    f = e.get('fdt', {})
    print('entry%02d id=%s rev=%s size=%d model=%r' % (e['index'], e.get('id'), e.get('rev'), e['dt_size'], f.get('model')))

# check dtbo entry structure: fragments + __fixups__/__symbols__
print('\n--- dtbo entry internal structure ---')
for i in (2, 0):
    raw = (EXT / 'dtbo' / ('entry%02d.dtb' % i)).read_bytes()
    fi = ai.parse_fdt(raw, 0)
    kids = [c['name'] for c in fi['tree']['children']]
    print('entry%02d children total=%d first=%s last=%s' % (i, len(kids), kids[:3], kids[-3:]))
    print('  root props:', sorted(fi['tree']['props']))
    for special in ('__fixups__', '__local_fixups__', '__symbols__'):
        node = next((c for c in fi['tree']['children'] if c['name'] == special), None)
        if node:
            print('  %s present, children=%d' % (special, len(node['children'])))
    # first fragment
    frag = next((c for c in fi['tree']['children'] if c['name'].startswith('fragment')), None)
    if frag:
        print('  %s props: %s children: %s' % (frag['name'], sorted(frag['props']),
                                               [c['name'] for c in frag['children']]))

# merge test with fdtoverlay
print('\n--- fdtoverlay merge tests ---')
merge_dir = EXT / 'merged'
merge_dir.mkdir(exist_ok=True)
results = []
for bi_ in range(3):
    basep = osdir / ('appended_fdt%d.dtb' % bi_)
    for ei in range(len(drep['entries'])):
        ep = EXT / 'dtbo' / ('entry%02d.dtb' % ei)
        outp = merge_dir / ('base%d_entry%02d.merged.dtb' % (bi_, ei))
        r = subprocess.run(['fdtoverlay', '-i', str(basep), '-o', str(outp), str(ep)],
                           capture_output=True, text=True)
        ok = r.returncode == 0 and outp.is_file()
        if not ok:
            print('base%d+entry%02d: FAIL rc=%d %s' % (bi_, ei, r.returncode, (r.stderr or '').strip()[:160]))
        else:
            try:
                m = ai.parse_fdt(outp.read_bytes(), 0)
                results.append({'base': bi_, 'entry': ei, 'model': m['model'],
                                'compatible': m['compatible'], 'mcells': m.get('qcom,msm-id'),
                                'bcells': m.get('qcom,board-id'),
                                'nodes': m['node_count'], 'rootparam': {k: v for k, v in m.items() if k.startswith('rootparam')}})
                print('base%d+entry%02d: OK nodes=%d model=%r board-id=%s msm-id=%s' % (
                    bi_, ei, m['node_count'], m['model'], m.get('qcom,board-id'), m.get('qcom,msm-id')))
            except Exception as ex:
                print('base%d+entry%02d: merged parse error %s' % (bi_, ei, ex))
json.dump({'bases': bases, 'merges': results}, (OUT / 'base-overlay-merge.json').open('w'),
          ensure_ascii=False, indent=2)

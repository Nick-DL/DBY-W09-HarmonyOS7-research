#!/usr/bin/env python3
import pathlib, sys, struct
ROOT = pathlib.Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09')
sys.path.insert(0, str(ROOT / 'work/dt-analysis'))
import analyze_images as ai  # noqa: E402

p = pathlib.Path('/var/tmp/matepad11-dt-build/dtb/DBY_W09_VD_overlay.dtbo')
t = ai.parse_fdt(p.read_bytes(), 0)
root = t['tree']
frags = [c for c in root['children'] if c['name'].startswith('fragment')]
print('root children:', [c['name'] for c in root['children']][:5], '... total', len(root['children']))
print('frag count', len(frags))
lf = next(c for c in root['children'] if c['name'] == '__local_fixups__')
lfnames = {c['name']: c for c in lf['children']}
for name in ('fragment@0', 'fragment@143', 'fragment@200', 'fragment@219'):
    f = next((c for c in frags if c['name'] == name), None)
    if not f:
        print(name, 'absent')
        continue
    tv = f['props'].get('target')
    print('\n%s target=%s tpath=%s lf_entry=%s' % (
        name, tv.hex() if tv else None,
        f['props'].get('target-path'),
        'yes' if name in lfnames else 'no'))
    ov = next(x for x in f['children'] if x['name'] == '__overlay__')
    print('  __overlay__ props:', sorted(ov['props'])[:10])
    print('  __overlay__ children:', [x['name'] for x in ov['children']][:10])
    if name in lfnames:
        def walk(n, d=0):
            print('   ' * d + lfnames[name]['name'] + '/' + n['name'] if d == 0 else '   ' * d + n['name'],
                  sorted(n['props'])[:3], 'kids:', [x['name'] for x in n['children']][:4])
            for c in n['children'][:4]:
                walk(c, d + 1)
        walk(lfnames[name])

# phandle map of local overlay tree: collect all 'phandle' props recursively
pmap = {}
def collect(n):
    v = n['props'].get('phandle')
    if v:
        pmap[struct.unpack('>I', v)[0]] = n['name']
    for c in n['children']:
        collect(c)
collect(root)
print('\nlocal phandle count:', len(pmap), 'sample:', list(pmap.items())[:8])
for name in ('fragment@200', 'fragment@219', 'fragment@143'):
    f = next((c for c in frags if c['name'] == name), None)
    if f and 'target' in f['props']:
        v = struct.unpack('>I', f['props']['target'])[0]
        print(name, 'target phandle 0x%x -> local node %r' % (v, pmap.get(v)))

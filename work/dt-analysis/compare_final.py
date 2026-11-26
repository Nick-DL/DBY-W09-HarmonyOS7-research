#!/usr/bin/env python3
"""Final comparison stage:
   A. merge every self-compiled DBY overlay onto the self-compiled kona-v2.1 base (fdtoverlay),
      override root props from the overlay (as the bootloader does) -> predicted final DT
   B. compare predicted final DTs against (a) the shipped entry merge and (b) the live DT
   C. build the entry<->variant mapping table with sizes/hashes and structural metrics
Phandle values are normalised through each tree's own phandle->path table so that only real
semantic differences are reported.
"""
import hashlib
import json
import pathlib
import struct
import subprocess
import sys

ROOT = pathlib.Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09')
OUT = ROOT / 'outputs/dt-analysis'
EXT = OUT / 'extracted'
BUILD = pathlib.Path('/var/tmp/matepad11-dt-build/dtb')
sys.path.insert(0, str(ROOT / 'work/dt-analysis'))
import analyze_images as ai  # noqa: E402


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def load(path):
    return ai.parse_fdt(pathlib.Path(path).read_bytes(), 0)


def phandles(tree):
    m = {}

    def walk(n, path=''):
        p = path + '/' + n['name'] if path else '/' + n['name']
        v = n['props'].get('phandle')
        if v and len(v) == 4:
            m[struct.unpack('>I', v)[0]] = p
        for c in n['children']:
            walk(c, p)
    walk(tree['tree'])
    return m


def flatten(node, path='', out=None):
    if out is None:
        out = {}
    out[path or '/'] = dict(node['props'])
    for c in node['children']:
        flatten(c, path + '/' + c['name'], out)
    return out


def norm_val(val, pm):
    """Return canonical value: strings as text, numeric values resolved to node paths when they
    are phandles, other numerics as ('u32s', tuple)."""
    if val is None:
        return None
    if val[:-1].isascii() and val.endswith(b'\0') and b'\0' not in val[:-1]:
        try:
            return ('str', val[:-1].decode())
        except Exception:
            pass
    if len(val) % 4 == 0 and len(val) >= 4:
        vals = struct.unpack('>%dI' % (len(val) // 4), val)
        if all(v in pm for v in vals):
            return ('refs', tuple(pm[v] for v in vals))
        return ('u32s', vals)
    return ('raw', val)


def tree_view(tree):
    flat = flatten(tree['tree'])
    pm = phandles(tree)
    out = {}
    for p, props in flat.items():
        out[p] = {k: norm_val(v, pm) for k, v in props.items() if k != 'phandle'}
    return out


def merge(base, overlay, dst):
    r = subprocess.run(['fdtoverlay', '-i', str(base), '-o', str(dst), str(overlay)],
                       capture_output=True, text=True)
    return r


def predict(base_path, ovl_path, dst):
    r = merge(base_path, ovl_path, dst)
    if r.returncode != 0:
        return None, r.stderr
    t = load(dst)
    ov = load(ovl_path)
    props = dict(t['tree']['props'])
    for k, v in ov['tree']['props'].items():
        props[k] = v
    t['tree']['props'] = props
    return tree_view(t), None


def diff(a, b):
    ka, kb = set(a), set(b)
    only_a = sorted(ka - kb)
    only_b = sorted(kb - ka)
    changed = []
    for p in sorted(ka & kb):
        if a[p] != b[p]:
            changed.append((p, {k: (a[p].get(k), b[p].get(k))
                                for k in set(a[p]) | set(b[p]) if a[p].get(k) != b[p].get(k)}))
    return only_a, only_b, changed


def main():
    base = BUILD / 'kona-v2.1.dtb'
    md = EXT / 'merged_final'
    md.mkdir(exist_ok=True)
    drep = json.loads((OUT / 'boot-dtbo-analysis.json').read_text(encoding='utf-8'))
    entries = drep['images']['dtbo.img']['entries']
    live = load(EXT / 'live.dtb')
    live_v = tree_view(live)

    rows = []
    print('=== compiled overlay -> shipped entry mapping ===')
    for e in entries:
        ep = EXT / 'dtbo' / ('entry%02d.dtb' % e['index'])
        ev = tree_view(load(ep))
        et = load(ep)
        bid = struct.unpack('>2I', et['tree']['props']['qcom,board-id'])
        cands = []
        for f in sorted(BUILD.glob('DBY_W09_V*_overlay.dtbo')):
            cv = tree_view(load(f))
            oa, ob, ch = diff(ev, cv)
            cands.append((len(oa) + len(ob) + len(ch), f.name, len(oa), len(ob), len(ch), oa, ob, ch))
        cands.sort()
        best = cands[0]
        row = {'entry_index': e['index'], 'board_id': list(bid), 'dt_size': e['dt_size'],
               'dt_offset': e['dt_offset'], 'entry_sha256': sha(ep),
               'compiled_variant': best[1].replace('DBY_', '').replace('_overlay.dtbo', ''),
               'compiled_path': str(BUILD / best[1]),
               'compiled_size': (BUILD / best[1]).stat().st_size,
               'compiled_sha256': sha(BUILD / best[1]),
               'same_bytes': sha(ep) == sha(BUILD / best[1]),
               'size_delta_shipped_minus_compiled': e['dt_size'] - (BUILD / best[1]).stat().st_size,
               'semantic_only_shipped': best[5][:20], 'semantic_only_compiled': best[6][:20],
               'semantic_changed': len(best[7]),
               'semantic_changed_examples': [p for p, _ in best[7][:10]],
               'runner_up': cands[1][1] if len(cands) > 1 else None}
        rows.append(row)
        print('entry%02d board-id=%s -> %-6s size %d vs %d (delta %+d) same_bytes=%s semantic_diff=%d' % (
            e['index'], bid, row['compiled_variant'], e['dt_size'], row['compiled_size'],
            row['size_delta_shipped_minus_compiled'], row['same_bytes'], best[0]))
        if best[0]:
            print('     only_shipped:', best[5][:8])
            print('     only_compiled:', best[6][:8])
            for p, d in best[7][:4]:
                print('     changed', p, list(d.items())[:2])

    print('\n=== predicted final DT: self-compiled base+overlay vs shipped base+entry vs live ===')
    # live additions that are expected (bootloader-injected)
    expected_extra = {'/chosen', '/memory', '/firmware/android/fstab'}
    for e in entries:
        if e['index'] != 2:
            continue
        shipped_pred, err = predict(EXT / 'boot/appended_fdt0.dtb',
                                    EXT / 'dtbo/entry02.dtb', md / 'shipped_base0_entry02.dtb')
        self_pred, err2 = predict(base, BUILD / 'DBY_W09_VD_overlay.dtbo',
                                  md / 'self_kona-v2.1_DBY_W09_VD.dtb')
        if self_pred is None:
            print('merge failed', err2)
            continue
        for name, other in (('shipped_merge', shipped_pred), ('live', live_v)):
            oa, ob, ch = diff(self_pred, other)
            print('\n-- self-compiled prediction vs %s: only_self=%d only_other=%d changed_propsets=%d' % (
                name, len(oa), len(ob), len(ch)))
            print('   only_self:', oa[:15])
            print('   only_other:', ob[:15])
            important = [(p, d) for p, d in ch if not p.startswith(('/__symbols__', '/firmware/android/fstab'))]
            print('   changed (non-symbols/fstab) count:', len(important))
            for p, d in important[:20]:
                print('     ', p, {k: (str(a)[:70], str(b)[:70]) for k, (a, b) in d.items()})
            if name == 'shipped_merge':
                rep_self_vs_shipped = {'only_self': oa, 'only_shipped': ob,
                                       'changed': [p for p, _ in ch],
                                       'changed_detail': {p: {k: [str(a), str(b)] for k, (a, b) in d.items()}
                                                          for p, d in ch}}
            else:
                rep_self_vs_live = {'only_self': oa, 'only_live': ob,
                                    'changed': [p for p, _ in ch],
                                    'changed_detail': {p: {k: [str(a), str(b)] for k, (a, b) in d.items()}
                                                       for p, d in ch}}

    result = {'mapping': rows,
              'self_vs_shipped_merge': rep_self_vs_shipped,
              'self_vs_live': rep_self_vs_live,
              'artifacts': {f.name: {'size': f.stat().st_size, 'sha256': sha(f)}
                            for f in sorted(list(BUILD.glob('*.dtb')) + list(BUILD.glob('*.dtbo')))},
              'live_dtb_sha256': sha(EXT / 'live.dtb')}
    (OUT / 'final-comparison.json').write_text(json.dumps(result, ensure_ascii=False, indent=2),
                                               encoding='utf-8')
    print('\nwrote', OUT / 'final-comparison.json')


if __name__ == '__main__':
    main()

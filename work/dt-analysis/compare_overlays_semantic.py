#!/usr/bin/env python3
"""Semantic comparison of two DTBO overlay DTBs: fragments are keyed by their target (symbol from
__fixups__, root, target-path, or local phandle), overlay contents are compared with phandle values
normalised to node paths."""
import pathlib
import struct
import sys

ROOT = pathlib.Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09')
sys.path.insert(0, str(ROOT / 'work/dt-analysis'))
import analyze_images as ai  # noqa: E402


def fixup_map(t):
    m = {}
    fx = next((c for c in t['tree']['children'] if c['name'] == '__fixups__'), None)
    if fx:
        for sym, v in fx['props'].items():
            for entry in v.split(b'\0'):
                if not entry:
                    continue
                parts = entry.decode('utf-8', 'replace').split(':')
                m[(parts[0], parts[1])] = sym
    return m


def phandle_map(t):
    m = {}

    def walk(n, path=''):
        p = path + '/' + n['name'] if path else '/' + n['name']
        v = n['props'].get('phandle')
        if v and len(v) == 4:
            m[struct.unpack('>I', v)[0]] = p
        for c in n['children']:
            walk(c, p)
    walk(t['tree'])
    return m


def norm_props(props, pmap):
    out = {}
    for k, v in props.items():
        if k == 'phandle':
            continue
        if len(v) % 4 == 0 and len(v) >= 4:
            vals = struct.unpack('>%dI' % (len(v) // 4), v)
            if all(x in pmap for x in vals):
                out[k] = tuple(pmap[x] for x in vals)
                continue
        out[k] = v
    return out


def flatten_rel(node, base_path=''):
    out = {}

    def walk(n, path):
        p = path + '/' + n['name'] if path else '/' + n['name']
        out[p] = n['props']
        for c in n['children']:
            walk(c, p)
    walk(node, '')
    return out


def fragments(t, pmap):
    fm = fixup_map(t)
    out = {}
    for c in t['tree']['children']:
        if not c['name'].startswith('fragment'):
            continue
        tp = '/' + c['name']
        tgt = c['props'].get('target')
        tpath = c['props'].get('target-path')
        key = None
        if tpath is not None:
            key = 'PATH:' + tpath.split(b'\0')[0].decode()
        elif tgt is not None and len(tgt) == 4:
            val = struct.unpack('>I', tgt)[0]
            sym = fm.get((tp, 'target'))
            if sym:
                key = 'SYM:' + sym
            elif val == 0xFFFFFFFF:
                key = 'ROOT'
            else:
                key = 'LOCAL:' + pmap.get(val, '0x%x' % val)
        else:
            key = 'UNKNOWN:' + c['name']
        ov = next((x for x in c['children'] if x['name'] == '__overlay__'), None)
        content = flatten_rel(ov) if ov else {}
        norm = {p: norm_props(pr, pmap) for p, pr in content.items()}
        out.setdefault(key, []).append(norm)
    # sort the content lists per key deterministically by json text
    for k in out:
        out[k].sort(key=lambda x: repr(x))
    return out


def compare(a_path, b_path):
    ta, tb = ai.parse_fdt(a_path.read_bytes(), 0), ai.parse_fdt(b_path.read_bytes(), 0)
    pa, pb = phandle_map(ta), phandle_map(tb)
    fa, fb = fragments(ta, pa), fragments(tb, pb)
    ra = {k: ta['tree']['props'] for k in ('root',)}
    print('\n=== %s vs %s ===' % (a_path.name, b_path.name))
    print('sizes: %d vs %d ; root props A=%s B=%s' % (
        a_path.stat().st_size, b_path.stat().st_size,
        sorted(ta['tree']['props']), sorted(tb['tree']['props'])))
    only_a = sorted(set(fa) - set(fb))
    only_b = sorted(set(fb) - set(fa))
    print('targets: A=%d B=%d only_A=%d only_B=%d' % (len(fa), len(fb), len(only_a), len(only_b)))
    print(' only A:', only_a[:15])
    print(' only B:', only_b[:15])
    diffs = []
    for k in sorted(set(fa) & set(fb)):
        if fa[k] != fb[k]:
            diffs.append(k)
    print(' targets with differing content: %d' % len(diffs))
    for k in diffs[:15]:
        ca, cb = fa[k], fb[k]
        print('  ', k, 'fragments A=%d B=%d' % (len(ca), len(cb)))
        for i, (x, y) in enumerate(zip(ca, cb)):
            ka, kb = set(x), set(y)
            oa, ob = sorted(ka - kb), sorted(kb - ka)
            ch = [p for p in sorted(ka & kb) if x[p] != y[p]]
            print('     frag#%d onlyA=%s onlyB=%s changed=%s' % (i, oa[:4], ob[:4], ch[:4]))
            for p in ch[:3]:
                da = {kk: (vv if len(vv) < 60 else vv[:60]) for kk, vv in x[p].items() if x[p].get(kk) != y.get(p, {}).get(kk)}
                db = {kk: (vv if len(vv) < 60 else vv[:60]) for kk, vv in y[p].items() if y[p].get(kk) != x.get(p, {}).get(kk)}
                print('        ', p, 'A:', da, 'B:', db)
    return {'only_a': only_a, 'only_b': only_b, 'content_diff': diffs,
            'size_a': a_path.stat().st_size, 'size_b': b_path.stat().st_size}


if __name__ == '__main__':
    build_sys = pathlib.Path('/var/tmp/matepad11-dt-build/test/vd_sysdtc.dtbo')
    shipped = ROOT / 'outputs/dt-analysis/extracted/dtbo/entry02.dtb'
    compare(build_sys, shipped)
    compile_k = pathlib.Path('/var/tmp/matepad11-dt-build/dtb/DBY_W09_VD_overlay.dtbo')
    compare(compile_k, shipped)

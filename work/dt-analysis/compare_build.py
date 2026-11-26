#!/usr/bin/env python3
"""Compare self-compiled DTBs/DTBOs with the DTs shipped inside the device images, and validate
that self-compiled base+overlay reproduces the live device tree."""
import hashlib
import json
import pathlib
import struct
import subprocess
import sys

ROOT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '/mnt/d/MatePad11/HarmonyOS7-DBY-W09')
OUT = ROOT / 'outputs/dt-analysis'
EXT = OUT / 'extracted'
BUILD = pathlib.Path('/var/tmp/matepad11-dt-build/dtb')
sys.path.insert(0, str(ROOT / 'work/dt-analysis'))
import analyze_images as ai  # noqa: E402


def sha256b(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def flatten(node, path='', out=None):
    if out is None:
        out = {}
    out[path or '/'] = dict(node['props'])
    for c in node['children']:
        flatten(c, (path + '/' + c['name']) if path else '/' + c['name'], out)
    return out


def tree_of(path):
    return ai.parse_fdt(path.read_bytes(), 0)


def diff_trees(a, b):
    ka, kb = set(a), set(b)
    only_a = sorted(ka - kb)
    only_b = sorted(kb - ka)
    changed = []
    for p in sorted(ka & kb):
        if a[p] != b[p]:
            d = [(k, a[p].get(k), b[p].get(k)) for k in sorted(set(a[p]) | set(b[p]))
                 if a[p].get(k) != b[p].get(k)]
            changed.append((p, d))
    return only_a, only_b, changed


def main():
    report = {}

    # ---------- 1) base DTBs: compiled vs boot.img-appended
    print('======== 1) kona SoC base DTBs: compiled vs boot.img appended ========')
    base_map = [('kona.dtb', 'appended_fdt2.dtb', 'kona v1'),
                ('kona-v2.dtb', 'appended_fdt1.dtb', 'kona v2'),
                ('kona-v2.1.dtb', 'appended_fdt0.dtb', 'kona v2.1')]
    bases = []
    for compiled, shipped, label in base_map:
        cp = BUILD / compiled
        sp = EXT / 'boot' / shipped
        same_bytes = cp.read_bytes() == sp.read_bytes()
        csha, ssha = sha256b(cp), sha256b(sp)
        ct, st = tree_of(cp), tree_of(sp)
        ca, sa = flatten(ct['tree']), flatten(st['tree'])
        only_a, only_b, changed = diff_trees(ca, sa)
        bases.append({'label': label, 'compiled': compiled, 'shipped': shipped,
                      'compiled_size': cp.stat().st_size, 'shipped_size': sp.stat().st_size,
                      'same_bytes': same_bytes, 'compiled_sha256': csha, 'shipped_sha256': ssha,
                      'nodes_compiled': len(ca), 'nodes_shipped': len(sa),
                      'only_compiled': len(only_a), 'only_shipped': len(only_b),
                      'changed': len(changed),
                      'msm_id_compiled': list(struct.unpack('>2I', ct['tree']['props']['qcom,msm-id'])),
                      'symbols_props_compiled': len(next((c for c in ct['tree']['children']
                                                          if c['name'] == '__symbols__'), {'props': {}})['props']),
                      'symbols_props_shipped': len(next((c for c in st['tree']['children']
                                                         if c['name'] == '__symbols__'), {'props': {}})['props'])})
        print('%-10s %-22s size %d/%d same_bytes=%s nodes %d/%d changed=%d msm-id=%s' % (
            label, compiled, cp.stat().st_size, sp.stat().st_size, same_bytes,
            len(ca), len(sa), len(changed), bases[-1]['msm_id_compiled']))
        if changed:
            for p, d in changed[:5]:
                print('   diff', p, d[:3])
    report['bases'] = bases

    # ---------- 2) map shipped dtbo entries to compiled DBY overlays
    print('\n======== 2) shipped dtbo entries vs compiled DBY overlays ========')
    drep = json.loads((OUT / 'boot-dtbo-analysis.json').read_text(encoding='utf-8'))
    entries = drep['images']['dtbo.img']['entries']
    compiled = {}
    for f in sorted(BUILD.glob('DBY_W09_V*_overlay.dtbo')):
        variant = f.name[len('DBY_'):-len('_overlay.dtbo')]
        t = tree_of(f)
        bid = list(struct.unpack('>2I', t['tree']['props']['qcom,board-id']))
        compiled[variant] = {'path': str(f), 'size': f.stat().st_size, 'sha256': sha256b(f),
                             'board_id': bid, 'tree': flatten(t['tree']), 'fdt': t}
        print('compiled %-6s board-id=%s size=%d sha256=%s' % (variant, bid, f.stat().st_size,
                                                               sha256b(f)[:16]))
    mapping = []
    for e in entries:
        ep = EXT / 'dtbo' / ('entry%02d.dtb' % e['index'])
        et = tree_of(ep)
        bid = list(struct.unpack('>2I', et['tree']['props']['qcom,board-id']))
        row = {'entry_index': e['index'], 'dt_size': e['dt_size'], 'dt_offset': e['dt_offset'],
               'board_id': bid, 'entry_sha256': sha256b(ep),
               'compiled_variant': None, 'compiled_sha256': None,
               'same_bytes': None, 'nodes_shipped': None, 'nodes_compiled': None,
               'only_shipped': None, 'only_compiled': None, 'changed': None,
               'symbols_props_shipped': len(next((c for c in et['tree']['children']
                                                  if c['name'] == '__symbols__'), {'props': {}})['props'])}
        m = [v for v, c in compiled.items() if c['board_id'] == bid]
        if m:
            variant = m[0]
            c = compiled[variant]
            es = flatten(et['tree'])
            oa, ob, ch = diff_trees(es, c['tree'])
            row.update(compiled_variant=variant, compiled_sha256=c['sha256'],
                       same_bytes=sha256b(ep) == c['sha256'],
                       nodes_shipped=len(es), nodes_compiled=len(c['tree']),
                       only_shipped=len(oa), only_compiled=len(ob), changed=len(ch),
                       symbols_props_compiled=len(next((x for x in c['fdt']['tree']['children']
                                                        if x['name'] == '__symbols__'), {'props': {}})['props']),
                       example_changed=[p for p, _ in ch[:10]],
                       example_only_shipped=oa[:10], example_only_compiled=ob[:10])
            print('entry%02d id=%s -> %-6s size %d/%d same_bytes=%s nodes %d/%d changed=%d' % (
                e['index'], bid, variant, e['dt_size'], c['size'], row['same_bytes'],
                len(es), len(c['tree']), len(ch)))
        else:
            print('entry%02d id=%s -> NO compiled match' % (e['index'], bid))
        mapping.append(row)
    report['dtbo_mapping'] = mapping

    # ---------- 3) reproduce live DT from self-compiled artifacts
    print('\n======== 3) self-compiled base + self-compiled W09_VD overlay vs live DT ========')
    live = tree_of(EXT / 'live.dtb')
    live_flat = flatten(live['tree'])
    merged_dir = EXT / 'merged_self'
    merged_dir.mkdir(exist_ok=True)
    vd_compiled = BUILD / 'DBY_W09_VD_overlay.dtbo'
    base_compiled = BUILD / 'kona-v2.1.dtb'
    mp = merged_dir / 'kona-v2.1 + DBY_W09_VD (compiled).merged.dtb'
    r = subprocess.run(['fdtoverlay', '-i', str(base_compiled), '-o', str(mp), str(vd_compiled)],
                       capture_output=True, text=True)
    print('fdtoverlay compiled base+overlay rc=%d %s' % (r.returncode, (r.stderr or '')[:120]))
    m = tree_of(mp)
    rp = dict(m['tree']['props'])
    for k, v in tree_of(vd_compiled)['tree']['props'].items():
        rp[k] = v
    m['tree']['props'] = rp
    pred = flatten(m['tree'])
    oa, ob, ch = diff_trees(pred, live_flat)
    print('nodes predicted=%d live=%d | only_predicted=%d only_live=%d changed_propsets=%d' % (
        len(pred), len(live_flat), len(oa), len(ob), len(ch)))
    print('root model:', m['model'])
    for p, d in ch[:12]:
        print('  changed', p, [(k, (a if isinstance(a, bytes) and len(a) < 40 else '...'),
                                (b if isinstance(b, bytes) and len(b) < 40 else '...')) for k, a, b in d[:3]])
    report['self_compiled_live_check'] = {
        'merge_rc': r.returncode, 'merge_stderr': r.stderr,
        'nodes_predicted': len(pred), 'nodes_live': len(live_flat),
        'only_predicted': oa, 'only_live': ob,
        'changed_count': len(ch), 'changed_paths': [p for p, _ in ch],
        'root_model': m['model'],
        'root_props': {k: (v.hex()) for k, v in rp.items()},
    }

    # ---------- 4) live vs shipped-path prediction (base0+entry02+root props), reuse
    rep2 = json.loads((OUT / 'live-vs-merged.json').read_text(encoding='utf-8'))
    report['shipped_path_live_check'] = {
        'nodes_predicted': rep2['predicted']['nodes'], 'nodes_live': rep2['live']['nodes'],
        'changed_count': len(rep2['diff_predicted_vs_live']['changed']),
        'only_predicted': rep2['diff_predicted_vs_live']['only_a'],
        'only_live': rep2['diff_predicted_vs_live']['only_b'],
        'changed_paths': [c['path'] for c in rep2['diff_predicted_vs_live']['changed']],
    }

    # ---------- 5) 4.3 firmware package boot.img DT region vs baseline
    print('\n======== 4) 4.3 package boot.img DT region vs baseline ========')
    fw_boot = pathlib.Path('/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/boot.img')
    fw = {}
    if fw_boot.is_file():
        data = fw_boot.read_bytes()
        (ksize,) = struct.unpack_from('<I', data, 8)
        (rsize,) = struct.unpack_from('<I', data, 16)
        (page,) = struct.unpack_from('<I', data, 36)
        (ver,) = struct.unpack_from('<I', data, 40)
        se = page + ((ksize + page - 1) // page) * page + ((rsize + page - 1) // page) * page
        footer = data.rfind(b'AVBf')
        orig = struct.unpack_from('>Q', data, footer + 16)[0] if footer > 0 else len(data)
        hits = ai.scan_fdt(data[se:orig], 'fw boot appended')
        fw = {'file': str(fw_boot), 'sha256': sha256b(fw_boot), 'kernel_size': ksize,
              'ramdisk_size': rsize, 'page_size': page, 'header_version': ver,
              'sections_end': se, 'original_image_size': orig,
              'fdts': [{'offset': se + h['offset'], 'size': h['totalsize'], 'model': h['model'],
                        'sha256': hashlib.sha256(data[se + h['offset']:se + h['offset'] + h['totalsize']]).hexdigest()}
                       for h in hits]}
        print(json.dumps(fw, indent=1))
        # compare to baseline base dtbs
        base_hashes = {b['shipped_sha256']: b['label'] for b in bases}
        for f_ in fw['fdts']:
            print('  4.3 fdt model=%r size=%d -> baseline match: %s' % (
                f_['model'], f_['size'], base_hashes.get(f_['sha256'], 'NONE')))
    report['firmware_4_3_boot'] = fw

    (OUT / 'build-vs-shipped.json').write_text(json.dumps(report, ensure_ascii=False, indent=2),
                                               encoding='utf-8')
    print('\nwrote', OUT / 'build-vs-shipped.json')


if __name__ == '__main__':
    main()

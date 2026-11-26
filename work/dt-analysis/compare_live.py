#!/usr/bin/env python3
"""Compare the reconstructed final DT (base DTB from boot.img + dtbo overlay) with the live DT.

live.dts was produced on-device from /sys/firmware/devicetree/base with dtc -I fs; we recompile
it to DTB, then flatten both trees to path->props and diff.
"""
import json
import pathlib
import struct
import subprocess
import sys

ROOT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '/mnt/d/MatePad11/HarmonyOS7-DBY-W09')
OUT = ROOT / 'outputs/dt-analysis'
EXT = OUT / 'extracted'
sys.path.insert(0, str(ROOT / 'work/dt-analysis'))
import analyze_images as ai  # noqa: E402


def to_dtb(dts: pathlib.Path, dtb: pathlib.Path) -> bool:
    r = subprocess.run(['dtc', '-I', 'dts', '-O', 'dtb', '-o', str(dtb), str(dts)],
                       capture_output=True, text=True)
    if r.returncode != 0:
        print('dtc failed for', dts, r.stderr[:400])
    return r.returncode == 0


def flatten(node, path='', out=None):
    if out is None:
        out = {}
    out[path or '/'] = {k: v for k, v in node['props'].items()}
    for c in node['children']:
        p = path + '/' + c['name'] if path else '/' + c['name']
        flatten(c, p, out)
    return out


def pstr(v):
    if v is None:
        return None
    try:
        s = v.split(b'\0')[0]
        if s and all(32 <= c < 127 or c in (9, 10) for c in s):
            return s.decode()
    except Exception:
        pass
    return '0x' + v.hex()


def summarize_diff(a: dict, b: dict, label_a, label_b, limit=25):
    ka, kb = set(a), set(b)
    only_a = sorted(ka - kb)
    only_b = sorted(kb - ka)
    changed = []
    for p in sorted(ka & kb):
        pa, pb = a[p], b[p]
        if pa != pb:
            details = []
            for k in sorted(set(pa) | set(pb)):
                if pa.get(k) != pb.get(k):
                    details.append((k, pstr(pa.get(k)), pstr(pb.get(k))))
            changed.append({'path': p, 'diffs': details})
    print('\n### %s vs %s' % (label_a, label_b))
    print('nodes: %s=%d %s=%d | only_%s=%d only_%s=%d changed_propsets=%d' % (
        label_a, len(ka), label_b, len(kb), label_a, len(only_a), label_b, len(only_b), len(changed)))
    print('only in %s (%d):' % (label_a, len(only_a)), only_a[:limit])
    print('only in %s (%d):' % (label_b, len(only_b)), only_b[:limit])
    print('changed nodes (%d):' % len(changed))
    for c in changed[:limit]:
        print('  ', c['path'])
        for k, va, vb in c['diffs'][:8]:
            sa = va if isinstance(va, str) and len(va) < 90 else (va[:90] + '...' if isinstance(va, str) else va)
            sb = vb if isinstance(vb, str) and len(vb) < 90 else (vb[:90] + '...' if isinstance(vb, str) else vb)
            print('     %-28s %r -> %r' % (k, sa, sb))
    return {'only_a': only_a, 'only_b': only_b, 'changed': changed}


def main():
    # 1) recompile live.dts
    live_dts = OUT / 'live.dts'
    live_dtb = EXT / 'live.dtb'
    assert to_dtb(live_dts, live_dtb), 'cannot compile live.dts'
    live = ai.parse_fdt(live_dtb.read_bytes(), 0)
    live_flat = flatten(live['tree'])
    print('live DT: nodes=%d sha256=%s' % (len(live_flat), ai.sha256(live_dtb.read_bytes())))
    print('live root props:', {k: pstr(v) for k, v in live['tree']['props'].items()})
    print('live has __symbols__:', '__symbols__' in live_flat,
          '| has /chosen:', '/chosen' in live_flat,
          '| has /firmware:', '/firmware' in live_flat,
          '| has /memory:', '/memory' in live_flat)
    print('live /chosen:', {k: pstr(v) for k, v in live_flat.get('/chosen', {}).items()})
    rm = [p for p in live_flat if p.startswith('/reserved-memory')]
    print('live reserved-memory nodes:', len(rm))

    # 2) predict final DT: base0 + entry02, then overlay root props override base root props
    base = (EXT / 'boot/appended_fdt0.dtb').read_bytes()
    entry = (EXT / 'dtbo/entry02.dtb').read_bytes()
    merged = (EXT / 'merged/base0_entry02.merged.dtb').read_bytes()
    m = ai.parse_fdt(merged, 0)
    mflat = flatten(m['tree'])
    ovl = ai.parse_fdt(entry, 0)
    # overlay root props override base root props (observed in live)
    rp = dict(m['tree']['props'])
    for k, v in ovl['tree']['props'].items():
        rp[k] = v
    m['tree']['props'] = rp
    predicted = flatten(m['tree'])
    print('\npredicted final DT (base0+entry02+overlay root props): nodes=%d' % len(predicted))
    print('predicted root props:', {k: pstr(v) for k, v in rp.items()})

    # write predicted dtb: patch root props back via dtc dts round-trip for reproducibility
    merged_dts = EXT / 'merged/base0_entry02.merged.dts'
    with merged_dts.open('w', encoding='utf-8') as f:
        subprocess.run(['dtc', '-I', 'dtb', '-O', 'dts', '-o', '-', str(EXT / 'merged/base0_entry02.merged.dtb')],
                       stdout=f, stderr=subprocess.DEVNULL)
    dts_txt = merged_dts.read_text(encoding='utf-8', errors='replace')

    rep = {'live': {'nodes': len(live_flat), 'root_props': {k: pstr(v) for k, v in live['tree']['props'].items()}},
           'predicted': {'nodes': len(predicted), 'root_props': {k: pstr(v) for k, v in rp.items()}}}
    rep['diff_predicted_vs_live'] = summarize_diff(predicted, live_flat, 'predicted', 'live')

    # 3) compare entry01..08 merged against entry02-merged to show per-variant differences
    print('\n### per-entry difference vs entry02 (merged on base0) ###')
    e2 = predicted
    per_entry = {}
    for ei in range(9):
        mp = EXT / 'merged' / ('base0_entry%02d.merged.dtb' % ei)
        if not mp.is_file():
            continue
        mm = ai.parse_fdt(mp.read_bytes(), 0)
        mf = flatten(mm['tree'])
        eo = ai.parse_fdt((EXT / 'dtbo' / ('entry%02d.dtb' % ei)).read_bytes(), 0)
        d = {'nodes': len(mf),
             'model': mm['model'],
             'overlay_board_id_cells': list(struct.unpack('>2I', eo['tree']['props']['qcom,board-id'])),
             'diff_vs_entry02': {'only': 0, 'changed': 0, 'examples': []}}
        only = sorted(set(mf) - set(e2))
        changed = []
        for p in sorted(set(mf) & set(e2)):
            if mf[p] != e2[p]:
                changed.append(p)
        d['diff_vs_entry02']['only'] = len(only)
        d['diff_vs_entry02']['changed'] = len(changed)
        d['diff_vs_entry02']['examples'] = (only[:8] + changed[:12])
        per_entry[ei] = d
        print('entry%02d board-id=%s nodes=%d only=%d changed=%d examples=%s' % (
            ei, d['overlay_board_id_cells'], len(mf), len(only), len(changed),
            (only[:4] + changed[:6])))
    rep['per_entry'] = per_entry

    (OUT / 'live-vs-merged.json').write_text(json.dumps(rep, ensure_ascii=False, indent=2), encoding='utf-8')
    print('\nwrote', OUT / 'live-vs-merged.json')
    print('live sha256', ai.sha256(live_dtb.read_bytes()))


if __name__ == '__main__':
    main()

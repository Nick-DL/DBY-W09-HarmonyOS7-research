#!/usr/bin/env python3
"""Detail probe: dtbo.img custom header, boot.img appended area, AVB footers, magics."""
import hashlib
import json
import pathlib
import struct
import sys

ROOT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '/mnt/d/MatePad11/HarmonyOS7-DBY-W09')
BASE = ROOT / 'outputs/baseline-20261107'


def hexdump(b: bytes, base: int, width: int = 32):
    out = []
    for off in range(0, len(b), width):
        chunk = b[off:off + width]
        hx = ' '.join('%02x' % c for c in chunk)
        asc = ''.join(chr(c) if 32 <= c < 127 else '.' for c in chunk)
        out.append('%08x  %-*s  %s' % (base + off, width * 3, hx, asc))
    return '\n'.join(out)


print('======== dtbo.img header 0..384 ========')
d = (BASE / 'dtbo.img').read_bytes()
print(hexdump(d[:384], 0))
print('\n======== dtbo.img 0..320 decoded as 10 u32 per line ========')
for i in range(0, 320, 40):
    vals = struct.unpack_from('<%dI' % (len(d[i:i + 40]) // 4), d, i)
    print('off %3d: %s' % (i, ' '.join('%d(0x%x)' % (v, v) for v in vals)))
print('\n======== dtbo.img tail 256 bytes ========')
print(hexdump(d[-256:], len(d) - 256))
print('\nAVB footer magic in dtbo at', d.rfind(b'AVBf'), 'of', len(d))
print('nonzero_after_3MB:', any(d[3 * 1024 * 1024:]))
print('last nonzero byte offset:', max((i for i, c in enumerate(d) if c), default=-1))

b = (BASE / 'boot.img').read_bytes()
print('\n======== boot.img tail 256 bytes ========')
print(hexdump(b[-256:], len(b) - 256))
print('AVB footer magic in boot at', b.rfind(b'AVBf'), 'of', len(b))
for name, magic in (('QCDT', b'QCDT'), ('DTBO', struct.pack('<I', 0xd7b7ab1e)),
                    ('DT_TABLE', struct.pack('<I', 0x00544454))):
    idxs = []
    start = 0
    while True:
        i = b.find(magic, start)
        if i < 0:
            break
        idxs.append(i)
        start = i + 1
    print('%s magic offsets in boot.img: %s' % (name, idxs[:20]))

# region after declared sections: dump around first appended FDT
print('\n======== boot.img around end-of-ramdisk / first appended FDT ========')
# header layout from analyze JSON if present
jf = ROOT / 'outputs/dt-analysis/boot-dtbo-analysis.json'
if jf.is_file():
    rep = json.loads(jf.read_text(encoding='utf-8'))
    bi = rep['images']['boot.img']
    for it in bi['layout']:
        print('layout:', it['section'], 'off', it['offset'], 'size', it['size'], 'sha256', it.get('sha256'),
              'detected', {k: v for k, v in it.get('detected', {}).items() if v not in (None, False, -1)})
    print('sections_end =', bi['sections_end'])
    se = bi['sections_end']
    print(hexdump(b[se - 64:se + 192], se - 64))
    print('\nwhole_image_fdt_models:', bi.get('whole_image_fdt_models'))
    for k, h in enumerate(bi.get('kernel_fdts', [])):
        pass

# find FDT headers in boot whole image and print models via direct parse of root strings
print('\n======== boot.img appended FDT summaries ========')
sys.path.insert(0, str(ROOT / 'work/dt-analysis'))
import analyze_images as ai  # noqa: E402

boot = b
hits = ai.scan_fdt(boot, 'boot whole')
for h in hits:
    print('off', h['offset'], 'size', h['totalsize'], 'model', repr(h['model']),
          'compatible', h['compatible'], 'board-id(le)', h['qcom,board-id'],
          'be', [struct.unpack_from('>I', struct.pack('<I', v))[0] if isinstance(v, int) else v for v in (h['qcom,board-id'] or [])])
    print('   root children:', h['children'][:12])

print('\n======== dtbo FDT summaries with big-endian cell decode ========')
dinfo = ai.parse_dtbo(d, 'dtbo-probe')
for e in dinfo['entries']:
    f = e.get('fdt', {})
    raw = d[e['dt_offset']:e['dt_offset'] + e['dt_size']]
    # find qcom,board-id raw bytes from root
    fi = ai.parse_fdt(raw, 0)
    props = fi['tree']['props']
    bid = props.get('qcom,board-id')
    cells = list(struct.unpack('>%dI' % (len(bid) // 4), bid)) if bid else None
    print('entry%02d off=%d size=%d model=%r compatible=%r children=%s' % (
        e['index'], e['dt_offset'], e['dt_size'], fi['model'], fi['compatible'],
        [c['name'] for c in fi['tree']['children']][:8]))
    print('   board-id cells(BE):', cells, 'msm-id:', props.get('qcom,msm-id'))
    # rootparam if present
    def walk(n, depth=0):
        if n['name'] == 'rootparam':
            print('   rootparam props:', {k: (v if len(v) < 40 else v[:40] + b'...') for k, v in n['props'].items()})
        for c in n['children']:
            walk(c, depth + 1)
    walk(fi['tree'])

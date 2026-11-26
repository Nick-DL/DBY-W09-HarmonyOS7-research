#!/usr/bin/env python3
"""Detail probe 2: boot header page tail, appended DTB region boundaries, compressed kernel."""
import gzip
import json
import pathlib
import struct
import sys

ROOT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '/mnt/d/MatePad11/HarmonyOS7-DBY-W09')
BASE = ROOT / 'outputs/baseline-20261107'
OUT = ROOT / 'outputs/dt-analysis'
sys.path.insert(0, str(ROOT / 'work/dt-analysis'))
import analyze_images as ai  # noqa: E402


def hexdump(b: bytes, base: int, width: int = 32):
    lines = []
    for off in range(0, len(b), width):
        chunk = b[off:off + width]
        hx = ' '.join('%02x' % c for c in chunk)
        asc = ''.join(chr(c) if 32 <= c < 127 else '.' for c in chunk)
        lines.append('%08x  %-*s  %s' % (base + off, width * 3, hx, asc))
    return '\n'.join(lines)


b = (BASE / 'boot.img').read_bytes()
rep = json.loads((OUT / 'boot-dtbo-analysis.json').read_text(encoding='utf-8'))
bi = rep['images']['boot.img']

print('======== header fields 1632..2048 ========')
print(hexdump(b[1632:2048], 1632))
print('\n======== v2 std fields ========')
for off, label, fmt in ((1632, 'recovery_dtbo_size', '<I'), (1636, 'recovery_dtbo_offset', '<Q'),
                        (1644, 'header_size', '<I'), (1660, 'dtb_size', '<I'),
                        (1664, 'dtb_addr', '<Q')):
    print('%-24s @%4d = %s' % (label, off, struct.unpack_from(fmt, b, off)[0]))
print('\n======== reserved / huawei area 1672..2048 as u32 ========')
vals = struct.unpack_from('<94I', b, 1672)
for i in range(0, len(vals), 8):
    print('off %4d: %s' % (1672 + i * 4, ' '.join('0x%08x' % v for v in vals[i:i + 8])))

# AVB footer decode (both boot and dtbo)
print('\n======== AVB footers ========')
for name in ('boot.img', 'dtbo.img'):
    data = (BASE / name).read_bytes()
    off = data.rfind(b'AVBf')
    magic, ver, orig, vb_off, vb_size = struct.unpack_from('>4sIIQQ', data, off)
    print(name, 'size', len(data), 'footer@', off, 'orig_size', orig, 'vbmeta_offset', vb_off,
          'vbmeta_size', vb_size, 'footer_hex', data[off:off + 64].hex())

# appended DTB region: from sections_end to original_image_size
se = bi['sections_end']
orig = struct.unpack_from('>Q', b, b.rfind(b'AVBf') + 16)[0]
print('\n======== boot appended region %d..%d ========' % (se, orig))
print('bytes:', orig - se)
print(hexdump(b[24519750:orig], 24519750))

# scan whole appended region for FDTs one more time + print 4th fdt
for h in ai.scan_fdt(b[se:orig], 'appended region'):
    h2 = dict(h)
    h2['offset'] += se
    print('appended FDT @%d size=%d model=%r' % (h2['offset'], h2['totalsize'], h2['model']))
    if h2['totalsize'] < 5000:
        print('  small FDT hex:', b[h2['offset']:h2['offset'] + h2['totalsize']].hex())

# decompress kernel
print('\n======== boot kernel section ========')
ksec = b[4096:4096 + bi['kernel_size']]
print('first bytes:', ksec[:16].hex())
try:
    img = gzip.decompress(ksec)
    print('decompressed Image size:', len(img), 'sha256', ai.sha256(img))
    print('ARM64 Image header:', 'magic@56:', img[56:60])
    print('text_offset:', struct.unpack_from('<Q', img, 8)[0], 'image_size:', struct.unpack_from('<Q', img, 16)[0],
          'flags:', struct.unpack_from('<Q', img, 24)[0], 'res4:', struct.unpack_from('<Q', img, 32)[0])
    hits = ai.scan_fdt(img, 'decompressed Image')
    (OUT / 'extracted').mkdir(exist_ok=True)
    (OUT / 'extracted' / 'boot.Image').write_bytes(img)
    if len(img) < 64 * 1024 * 1024:
        pass
except Exception as e:
    print('gzip decompress failed:', e)

# full cmdline & extra cmdline
print('\n======== boot cmdline ========')
print('cmdline:', repr(b[64:576].split(b'\0')[0].decode('ascii', 'replace')))
print('extra_cmdline:', repr(b[608:1632].split(b'\0')[0].decode('ascii', 'replace')))
print('name:', repr(b[48:64].split(b'\0')[0]))
print('id:', b[576:608].hex())
print('\n======== boot ramdisk cpio list ========')
print(json.dumps(bi.get('ramdisk_decode', {}).get('cpio_files'), indent=1))

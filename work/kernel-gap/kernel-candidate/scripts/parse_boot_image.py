#!/usr/bin/env python3
"""Parse DBY-W09 Android boot/recovery image headers and segments (read-only).

Layout observed on stock DBY images (Huawei 4.3):
  page(4096) | ANDROID! v2 header | kernel(gzip) | ramdisk(gzip cpio) |
  second (may be 0) | recovery_dtbo (v1 field) | dtb tail / rest of partition.

Also scans for AVB footer magic ("AVBf"), DTB magic (0xd00dfeed), gzip magic,
and Huawei signature-like markers so the flash plan can state the structural risk.
"""
import hashlib
import json
import struct
import sys
from pathlib import Path

MAGIC = b'ANDROID!'


def align(x, page):
    return (x + page - 1) // page * page


def find_all(data, pat):
    out = []
    i = data.find(pat)
    while i >= 0:
        out.append(i)
        i = data.find(pat, i + 1)
        if len(out) > 50:
            break
    return out


def parse(path):
    p = Path(path)
    data = p.read_bytes()
    info = {
        'path': str(p),
        'size': len(data),
        'sha256': hashlib.sha256(data).hexdigest(),
        'magic': data[:8].decode('latin1'),
    }
    if data[:8] != MAGIC:
        info['error'] = 'missing ANDROID! magic'
        return info, data
    fields = list(struct.unpack_from('<10I', data, 8))
    (ksize, kaddr, rsize, raddr, ssize, saddr, taddr, page, hver, osver) = fields
    info.update(dict(kernel_size=ksize, kernel_addr=hex(kaddr), ramdisk_size=rsize,
                     ramdisk_addr=hex(raddr), second_size=ssize, second_addr=hex(saddr),
                     tags_addr=hex(taddr), page_size=page, header_version=hver,
                     os_version=hex(osver)))
    koff = page
    roff = page + align(ksize, page)
    soff = roff + align(rsize, page)
    info.update(kernel_off=koff, ramdisk_off=roff, second_off=soff)
    info['kernel_sha256'] = hashlib.sha256(data[koff:koff + ksize]).hexdigest()
    info['kernel_head_hex'] = data[koff:koff + 8].hex()
    info['kernel_gzip'] = data[koff:koff + 2] == b'\x1f\x8b'
    info['ramdisk_sha256'] = hashlib.sha256(data[roff:roff + rsize]).hexdigest()
    info['ramdisk_head_hex'] = data[roff:roff + 8].hex()
    info['ramdisk_gzip'] = data[roff:roff + 2] == b'\x1f\x8b'
    if ssize:
        info['second_sha256'] = hashlib.sha256(data[soff:soff + ssize]).hexdigest()

    # Android boot header v1/v2 extra fields (after extra_cmdline at 1608)
    ext = {}
    if hver >= 1 and len(data) >= page:
        try:
            rdtbo_size, = struct.unpack_from('<I', data, 1608)
            rdtbo_off, = struct.unpack_from('<Q', data, 1612)
            hdr_size, = struct.unpack_from('<I', data, 1620)
            ext.update(recovery_dtbo_size=rdtbo_size, recovery_dtbo_offset=rdtbo_off,
                       header_size=hdr_size)
        except struct.error:
            pass
    if hver >= 2:
        try:
            dtb_size, = struct.unpack_from('<I', data, 1624)
            dtb_addr, = struct.unpack_from('<Q', data, 1628)
            ext.update(dtb_size=dtb_size, dtb_addr=dtb_addr)
        except struct.error:
            pass
        # v2 DTB segment offset: after recovery_dtbo (if any), page aligned
        base = page
        base = align(base + ksize, page)
        base = align(base + rsize, page)
        base = align(base + ssize, page)
        if ext.get('recovery_dtbo_size'):
            base = align(base + ext['recovery_dtbo_size'], page)
        ext['dtb_off'] = base
        if ext.get('dtb_size'):
            ext['dtb_sha256'] = hashlib.sha256(data[base:base + ext['dtb_size']]).hexdigest()
    info['header_extra'] = ext
    info['name'] = data[48:64].split(b'\0')[0].decode('latin1', 'replace')
    info['cmdline'] = data[64:576].split(b'\0')[0].decode('latin1', 'replace')
    info['extra_cmdline'] = data[584:1608].split(b'\0')[0].decode('latin1', 'replace')

    # structural scans
    info['avb_footer_offsets'] = find_all(data, b'AVBf')
    info['dtb_magic_offsets'] = find_all(data, b'\xd0\x0d\xfe\xed')[:10]
    info['gzip_offsets_after_ramdisk'] = find_all(data[soff:], b'\x1f\x8b\x08')[:10]
    for marker in (b'HARMONY', b'Huawei', b'HUAWEI', b'BOOT_MAGIC', b'androidboot'):
        offs = find_all(data, marker)[:5]
        if offs:
            info[f'marker_{marker.decode()}'] = offs
    # tail = everything after second segment (holds vendor prefix + appended DTBs)
    tail_off = align(soff + ssize, page) if ssize else soff
    info['tail_off'] = tail_off
    info['tail_size'] = len(data) - tail_off
    info['tail_sha256'] = hashlib.sha256(data[tail_off:]).hexdigest()
    info['zeros_tail'] = len(data) - len(data.rstrip(b'\x00'))
    return info, data


if __name__ == '__main__':
    out = {}
    for i, path in enumerate(sys.argv[1:], 1):
        info, _ = parse(path)
        out[Path(path).name] = info
        print(json.dumps(info, indent=1))
        print('---')
    if len(sys.argv) > 2:
        Path(sys.argv[1]).with_suffix('.parse.json')  # no-op marker
    Path('/tmp/boot-parse-last.json').write_text(json.dumps(out, indent=1))

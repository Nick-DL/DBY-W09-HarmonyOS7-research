#!/usr/bin/env python3
"""Build the candidate boot/recovery image by replacing ONLY the kernel.

Layout policy ("header-consistent core, fixed tail"):
  [page 4096][header (kernel_size updated)][kernel(new)][zero pad to new ramdisk off]
  [embedded ramdisk = stock bytes, at the offset implied by the new header]
  [zero gap][stock tail bytes at the ORIGINAL stock tail offset (DTBs + AVB footer)]
  total size == stock partition size.

Why this layout:
 - bootloaders compute ramdisk offset as page+align(kernel_size), so the embedded
   ramdisk/boot image core must stay self-consistent after the kernel size change;
 - the appended DTB blobs and the AVB footer at the end of the partition are kept
   at their original absolute offsets (fixed tail), avoiding the 8 KiB shifts of
   the generic repack that most likely caused the K1 recovery-image failure;
 - ramdisk content is the stock stub (device actually boots its initrd from the
   separate `ramdisk` / `recovery_ramdisk` partitions, but a valid embedded
   ramdisk keeps the header consistent for any bootloader that loads it).
"""
import argparse
import hashlib
import json
import struct
from pathlib import Path

MAGIC = b'ANDROID!'


def align(x, page):
    return (x + page - 1) // page * page


def sha(b):
    return hashlib.sha256(b).hexdigest()


def dtb_offsets(data, limit=12):
    offs = []
    i = data.find(b'\xd0\x0d\xfe\xed')
    while i >= 0 and len(offs) < limit:
        offs.append(i)
        i = data.find(b'\xd0\x0d\xfe\xed', i + 1)
    return offs


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--stock', required=True)
    ap.add_argument('--kernel', required=True)
    ap.add_argument('--out', required=True)
    ap.add_argument('--report', required=True)
    a = ap.parse_args()

    stock = Path(a.stock).read_bytes()
    kernel = Path(a.kernel).read_bytes()
    assert stock[:8] == MAGIC, 'stock image missing ANDROID! magic'
    assert kernel[:2] == b'\x1f\x8b', 'new kernel is not gzip (Image.gz expected)'
    (ksize, kaddr, rsize, raddr, ssize, saddr, taddr, page, hver, osver) = struct.unpack_from('<10I', stock, 8)
    assert hver == 2 and page == 4096, f'unexpected header v{hver} page {page}'

    koff = page
    old_roff = page + align(ksize, page)
    old_soff = old_roff + align(rsize, page)
    stock_tail_off = align(old_soff + ssize, page)
    new_roff = page + align(len(kernel), page)
    new_soff = new_roff + align(rsize, page)
    if new_soff > stock_tail_off:
        raise SystemExit(f'new kernel too large: new tail start {new_soff} > stock tail {stock_tail_off}')
    if new_roff + rsize > stock_tail_off:
        raise SystemExit('embedded ramdisk would overlap stock tail')

    header = bytearray(stock[:page])
    struct.pack_into('<I', header, 8, len(kernel))

    ramdisk = stock[old_roff:old_roff + rsize]
    tail = stock[stock_tail_off:]
    body = bytes(header) + kernel
    body += b'\x00' * (new_roff - len(body))
    body += ramdisk
    body += b'\x00' * (stock_tail_off - len(body))
    out = body + tail
    assert len(out) == len(stock), f'size changed: {len(out)} != {len(stock)}'
    Path(a.out).write_bytes(out)

    rep = {
        'stock': str(a.stock), 'stock_size': len(stock), 'stock_sha256': sha(stock),
        'kernel_source': str(a.kernel), 'kernel_size_new': len(kernel), 'kernel_sha256_new': sha(kernel),
        'kernel_size_stock': ksize, 'kernel_sha256_stock': sha(stock[koff:koff + ksize]),
        'page_size': page, 'header_version': hver,
        'kernel_off': koff,
        'old_ramdisk_off': old_roff, 'new_ramdisk_off': new_roff,
        'old_tail_off': stock_tail_off, 'new_tail_off_implied': new_soff,
        'fixed_tail_off': stock_tail_off,
        'gap_before_tail': stock_tail_off - new_soff,
        'ramdisk_size': rsize, 'tail_size': len(tail),
        'candidate': str(a.out), 'candidate_size': len(out), 'candidate_sha256': sha(out),
    }
    nksize, = struct.unpack_from('<I', out, 8)
    n_roff = page + align(nksize, page)
    n_soff = n_roff + align(rsize, page)
    rep.update({
        'reparse_kernel_size': nksize,
        'reparse_ramdisk_off': n_roff,
        'header_consistent_ramdisk_off': n_roff == new_roff,
        'kernel_extract_matches_new': out[koff:koff + len(kernel)] == kernel,
        'kernel_region_padding_zero': out[koff + len(kernel):new_roff] == b'\x00' * (new_roff - koff - len(kernel)),
        'embedded_ramdisk_bytes_identical_to_stock': out[new_roff:new_roff + rsize] == ramdisk,
        'embedded_ramdisk_at_header_offset': out[n_roff:n_roff + rsize] == ramdisk,
        'tail_bytes_identical_at_stock_offset': out[stock_tail_off:] == tail,
        'gap_zero': out[new_soff:stock_tail_off] == b'\x00' * (stock_tail_off - new_soff),
        'header_diff_offsets': [i for i in range(page) if out[i] != stock[i]],
        'cmdline_identical': out[64:576] == stock[64:576],
        'avb_footer_identical_at_end': out[len(out) - 64:] == stock[len(stock) - 64:],
        'stock_avb_footer_sha256': sha(stock[len(stock) - 64:]),
        'dtb_offsets_stock': dtb_offsets(stock),
        'dtb_offsets_candidate': dtb_offsets(out),
    })
    rep['dtb_blocks_identical_positions'] = rep['dtb_offsets_stock'] == rep['dtb_offsets_candidate']
    ok = (rep['header_consistent_ramdisk_off'] and rep['kernel_extract_matches_new']
          and rep['kernel_region_padding_zero'] and rep['embedded_ramdisk_bytes_identical_to_stock']
          and rep['embedded_ramdisk_at_header_offset'] and rep['tail_bytes_identical_at_stock_offset']
          and rep['gap_zero'] and rep['cmdline_identical'] and rep['avb_footer_identical_at_end']
          and rep['dtb_blocks_identical_positions'] and rep['candidate_size'] == rep['stock_size'])
    rep['VERIFIED'] = ok
    Path(a.report).write_text(json.dumps(rep, indent=1))
    print(json.dumps(rep, indent=1))
    if not ok:
        raise SystemExit('VERIFICATION FAILED')


if __name__ == '__main__':
    main()

#!/usr/bin/env python3
"""DBY-W09 boot.img / dtbo.img structural analyser.

Read-only: opens the baseline images from outputs/baseline-20261107, extracts
sections into outputs/dt-analysis/extracted/ and writes a JSON summary.

Run (WSL):  python3 /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dt-analysis/analyze_images.py
Run (Win):  python work\\dt-analysis\\analyze_images.py D:\\MatePad11\\HarmonyOS7-DBY-W09
"""
import gzip
import hashlib
import json
import lzma
import pathlib
import struct
import sys
import zlib

FDT_MAGIC = 0xD00DFEED
DTBO_MAGIC = 0xD7B7AB1E
DT_TABLE_MAGIC = 0x00544454  # bytes 54 44 54 00 -> "TDT\0" (qcom DT_TABLE)


def default_root() -> pathlib.Path:
    if len(sys.argv) > 1:
        return pathlib.Path(sys.argv[1]).resolve()
    here = pathlib.Path(__file__).resolve()
    win = here.parents[2] if len(here.parents) > 2 else here.parent
    if (win / 'outputs/baseline-20261107').is_dir():
        return win
    p = pathlib.Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09')
    return p


ROOT = default_root()
BASE = ROOT / 'outputs/baseline-20261107'
OUT = ROOT / 'outputs/dt-analysis'
EXTRACT = OUT / 'extracted'
OUT.mkdir(parents=True, exist_ok=True)
EXTRACT.mkdir(parents=True, exist_ok=True)


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def align(n: int, page: int) -> int:
    return (n + page - 1) // page * page


# ---------------------------------------------------------------- FDT parsing
FDT_BEGIN_NODE, FDT_END_NODE, FDT_PROP, FDT_NOP, FDT_END = 1, 2, 3, 4, 9


def parse_fdt(blob: bytes, off: int = 0, max_depth: int = 40) -> dict:
    """Parse a flattened device tree at blob[off:]; returns dict with tree/root props."""
    (magic, totalsize, off_struct, off_strings, off_rsvmap, version,
     last_comp_version, boot_cpuid, size_strings, size_struct) = struct.unpack_from('>10I', blob, off)
    if magic != FDT_MAGIC:
        raise ValueError('bad FDT magic 0x%08x' % magic)
    if totalsize < 40 or off + totalsize > len(blob) + 16:
        raise ValueError('FDT totalsize %d out of range (blob %d)' % (totalsize, len(blob)))
    strings = blob[off + off_strings: off + off_strings + size_strings]
    tree = blob[off + off_struct: off + off_struct + size_struct]
    pos = 0
    stack = []
    root = None
    node = None
    node_count = 0
    while pos + 4 <= len(tree):
        (tok,) = struct.unpack_from('>I', tree, pos)
        pos += 4
        if tok == FDT_BEGIN_NODE:
            end = tree.index(b'\0', pos)
            name = tree[pos:end].decode('ascii', 'replace')
            pos = (end + 4) & ~3
            node_count += 1
            new = {'name': name or '/', 'props': {}, 'children': []}
            if stack:
                stack[-1]['children'].append(new)
            else:
                root = new
            stack.append(new)
            node = new
        elif tok == FDT_END_NODE:
            if stack:
                stack.pop()
            node = stack[-1] if stack else None
        elif tok == FDT_PROP:
            length, nameoff = struct.unpack_from('>II', tree, pos)
            pos += 8
            val = tree[pos:pos + length]
            pos = (pos + length + 3) & ~3
            nm_end = strings.find(b'\0', nameoff)
            nm = strings[nameoff:nm_end].decode('ascii', 'replace')
            if node is not None:
                node['props'][nm] = val
        elif tok == FDT_NOP:
            continue
        elif tok == FDT_END:
            break
        else:
            raise ValueError('bad FDT token 0x%x at %d' % (tok, pos - 4))
    if root is None:
        raise ValueError('no root node')

    def cstr(v):
        return v.split(b'\0')[0].decode('utf-8', 'replace')

    def prop_str(n, p):
        return cstr(n['props'][p]) if p in n['props'] else None

    def prop_u32(n, p):
        return struct.unpack('<I', n['props'][p][:4])[0] if p in n['props'] and len(n['props'][p]) >= 4 else None

    def prop_list(n, p):
        v = n['props'].get(p)
        if v is None:
            return None
        return [x.decode('utf-8', 'replace') for x in v.split(b'\0') if x]

    info = {
        'offset': off,
        'totalsize': totalsize,
        'version': version,
        'last_comp_version': last_comp_version,
        'size_dt_strings': size_strings,
        'size_dt_struct': size_struct,
        'node_count': node_count,
        'root_name': root['name'],
        'model': prop_str(root, 'model'),
        'compatible': prop_list(root, 'compatible'),
        'qcom,board-id': None,
        'qcom,msm-id': None,
        'qcom,board-name': prop_str(root, 'qcom,board-name'),
        'root_props': sorted(root['props'].keys()),
        'children': [c['name'] for c in root['children']][:200],
        'tree': root,
    }
    for p in ('qcom,board-id', 'qcom,msm-id'):
        v = root['props'].get(p)
        if v and len(v) >= 8:
            # DT cells are big-endian
            info[p] = list(struct.unpack('>II', v[:8]))
        elif v and len(v) >= 4:
            info[p] = list(struct.unpack('>I', v[:4]))
    # board name / product name often live under /rootparam in Huawei DTBs
    for ch in root['children']:
        if ch['name'] == 'rootparam':
            for k in ('qcom,board_name', 'qcom,product_name', 'hardware_version',
                      'qcom,boardid', 'huawei,modem_id'):
                v = ch['props'].get(k)
                if v is not None:
                    try:
                        info['rootparam:' + k] = cstr(v) if b'\0' in v else list(struct.unpack('>%dI' % (len(v) // 4), v[:len(v) // 4 * 4]))
                    except Exception:
                        pass
    return info


def scan_fdt(blob: bytes, label: str) -> list:
    """Find every well-formed FDT in a byte blob, return list of parse results."""
    hits = []
    start = 0
    while True:
        i = blob.find(b'\xd0\x0d\xfe\xed', start)
        if i < 0:
            break
        if i + 40 <= len(blob):
            try:
                info = parse_fdt(blob, i)
                if info['totalsize'] <= len(blob) - i:
                    hits.append(info)
                    start = i + max(4, info['totalsize'])
                    continue
            except Exception:
                pass
        start = i + 4
    print(f'[fdt-scan] {label}: {len(hits)} FDT(s) at offsets {[h["offset"] for h in hits]}')
    return hits


def summary(info: dict) -> dict:
    d = {k: v for k, v in info.items() if k != 'tree'}
    return d


def write_fdt(info: dict, blob: bytes, path: pathlib.Path, label: str):
    raw = blob[info['offset']: info['offset'] + info['totalsize']]
    path.write_bytes(raw)
    info['extracted'] = str(path.relative_to(ROOT))
    info['sha256'] = sha256(raw)
    print(f'   -> {label}: {path.name} {len(raw)} bytes sha256={info["sha256"][:16]}...')


# ---------------------------------------------------------------- ramdisk / cpio
def decode_cpio(data: bytes, label: str) -> dict:
    res = {'label': label, 'size': len(data), 'compression': 'none'}
    raw = data
    if data[:2] == b'\x1f\x8b':
        res['compression'] = 'gzip'
        raw = gzip.decompress(data)
    elif data[:4] == b'\x28\xb5\x2f\xfd':
        res['compression'] = 'zstd'
        try:
            import zstandard  # type: ignore
            raw = zstandard.ZstdDecompressor().decompress(data)
        except Exception:
            res['error'] = 'python zstandard missing'
            return res
    elif data[:4] == b'\x04\x22\x4d\x18':
        res['compression'] = 'lz4'
        res['error'] = 'lz4 decompressor not wired'
        return res
    elif data[:6] == b'\xfd7zXZ\x00':
        res['compression'] = 'xz'
        raw = lzma.decompress(data)
    res['uncompressed_size'] = len(raw)
    files = []
    pos = 0
    while raw[pos:pos + 6] in (b'070701', b'070702') and pos + 110 <= len(raw):
        h = [int(raw[pos + 6 + i * 8: pos + 14 + i * 8], 16) for i in range(13)]
        size, nlen = h[6], h[11]
        name = raw[pos + 110: pos + 110 + nlen - 1].decode('utf-8', 'replace')
        dataoff = (pos + 110 + nlen + 3) // 4 * 4
        if name == 'TRAILER!!!':
            break
        files.append({'path': name, 'size': size, 'mode': oct(h[1])})
        pos = (dataoff + size + 3) // 4 * 4
    res['cpio_files'] = files
    res['cpio_count'] = len(files)
    print(f'[ramdisk] {label}: {len(data)} bytes comp={res["compression"]} '
          f'uncomp={res.get("uncompressed_size")} cpio_entries={len(files)}')
    return res


# ---------------------------------------------------------------- boot header
def parse_boot(data: bytes, name: str) -> dict:
    assert data[:8] == b'ANDROID!', f'{name}: not an Android boot image'
    (kernel_size, kernel_addr, ramdisk_size, ramdisk_addr, second_size,
     second_addr, tags_addr, page_size, header_version, os_version) = struct.unpack_from('<10I', data, 8)
    info = {
        'image': name, 'file_size': len(data), 'sha256': sha256(data),
        'magic': 'ANDROID!',
        'kernel_size': kernel_size, 'kernel_addr': hex(kernel_addr),
        'ramdisk_size': ramdisk_size, 'ramdisk_addr': hex(ramdisk_addr),
        'second_size': second_size, 'second_addr': hex(second_addr),
        'tags_addr': hex(tags_addr), 'page_size': page_size,
        'header_version': header_version, 'os_version_raw': hex(os_version),
        'os_version': '%d.%d.%d' % ((os_version >> 25) & 0x7f, (os_version >> 18) & 0x7f, (os_version >> 11) & 0x7f),
        'name': data[48:64].split(b'\0')[0].decode('ascii', 'replace'),
        'cmdline': (data[64:576] + data[608:1632]).split(b'\0')[0].decode('ascii', 'replace'),
    }
    if header_version >= 1:
        rd_size, rd_off = struct.unpack_from('<IQ', data, 1632)
        (hdr_size,) = struct.unpack_from('<I', data, 1644)
        info.update(recovery_dtbo_size=rd_size, recovery_dtbo_offset=rd_off, header_size=hdr_size)
    if header_version >= 2:
        (dtb_size, dtb_addr) = struct.unpack_from('<IQ', data, 1660)
        info.update(dtb_size=dtb_size, dtb_addr=hex(dtb_addr))
    # section layout
    off = page_size
    layout = []
    for sec, sz in (('kernel', kernel_size), ('ramdisk', ramdisk_size),
                    ('second', second_size)):
        layout.append({'section': sec, 'offset': off, 'size': sz})
        off += align(sz, page_size)
    if header_version >= 1 and info.get('recovery_dtbo_size'):
        layout.append({'section': 'recovery_dtbo', 'offset': off,
                       'size': info['recovery_dtbo_size'],
                       'declared_offset': info['recovery_dtbo_offset']})
        off += align(info['recovery_dtbo_size'], page_size)
    if header_version >= 2 and info.get('dtb_size'):
        layout.append({'section': 'dtb', 'offset': off, 'size': info['dtb_size'],
                       'declared_addr': info['dtb_addr']})
        off += align(info['dtb_size'], page_size)
    info['layout'] = layout
    info['sections_end'] = off
    # extract sections
    secdir = EXTRACT / name
    secdir.mkdir(exist_ok=True)
    for item in layout:
        blob = data[item['offset']: item['offset'] + item['size']]
        p = secdir / (item['section'] + '.bin')
        p.write_bytes(blob)
        item['sha256'] = sha256(blob)
        item['extracted'] = str(p.relative_to(ROOT))
        # what is it?
        kind = classify(blob)
        item['detected'] = kind
    return info


def classify(blob: bytes) -> dict:
    d = {'fdt_magic_at0': blob[:4] == b'\xd0\x0d\xfe\xed',
         'qcdt': blob.find(b'QCDT'), 'dt_table_le': blob.find(struct.pack('<I', DT_TABLE_MAGIC)),
         'dtbo_magic': blob.find(struct.pack('<I', DTBO_MAGIC)),
         'gzip': blob[:2] == b'\x1f\x8b', 'zstd': blob[:4] == b'\x28\xb5\x2f\xfd',
         'lz4': blob[:4] == b'\x04\x22\x4d\x18', 'cpio': blob[:6] in (b'070701', b'070702'),
         'elf': blob[:4] == b'\x7fELF', 'xz': blob[:6] == b'\xfd7zXZ\x00'}
    return d


# ---------------------------------------------------------------- dtbo image
def parse_dtbo(data: bytes, name: str) -> dict:
    info = {'image': name, 'file_size': len(data), 'sha256': sha256(data), 'entries': []}
    magic_be = struct.unpack_from('>I', data, 0)[0]
    info['first_u32_be'] = hex(magic_be)
    info['first_16_bytes'] = data[:16].hex()
    entries = []
    page_size = 2048
    if magic_be == DTBO_MAGIC:
        # Huawei/Android DTBO image, big-endian fields, 8 x u32 header:
        #   magic, total_size, header_size, entry_size, entry_count,
        #   entries_offset, page_size, version
        (magic, total_size, header_size, entry_size, entry_count,
         entries_offset, page_size, version) = struct.unpack_from('>8I', data, 0)
        info.update(format='android_dtbo_be', magic=hex(magic), total_size=total_size,
                    header_size=header_size, entry_size=entry_size,
                    entry_count=entry_count, entries_offset=entries_offset,
                    page_size=page_size, version=version)
        for i in range(entry_count):
            off = entries_offset + i * entry_size
            dt_size, dt_offset, dt_id, dt_rev = struct.unpack_from('>4I', data, off)
            entries.append({'index': i, 'dt_size': dt_size, 'dt_offset': dt_offset,
                            'id': dt_id, 'rev': dt_rev, 'entry_offset': off,
                            'entry_size': entry_size})
    elif magic_be == 0x54444351:  # 'QCDT'
        info['format'] = 'qcdt'
        (version,) = struct.unpack_from('>I', data, 4)
        (num, entries_offset, _, total_size) = struct.unpack_from('>4I', data, 8)
        info.update(version=version, entry_count=num, entries_offset=entries_offset)
        for i in range(num):
            dt_size, dt_offset, dt_id = struct.unpack_from('>3I', data, entries_offset + i * 12)
            entries.append({'index': i, 'dt_size': dt_size, 'dt_offset': dt_offset, 'id': dt_id})
    else:
        info['format'] = 'unknown'
        # fall back: scan FDTs directly
        hits = scan_fdt(data, name)
        for k, h in enumerate(hits):
            entries.append({'index': k, 'dt_size': h['totalsize'], 'dt_offset': h['offset'],
                            'id': None, '_info': summary(h)})
        info['scanned_fdts'] = len(hits)
    info['entries'] = entries
    # parse each entry's FDT
    for e in entries:
        blob = data[e['dt_offset']: e['dt_offset'] + e['dt_size']]
        p = EXTRACT / name
        p.mkdir(exist_ok=True)
        fp = p / ('entry%02d.dtb' % e['index'])
        fp.write_bytes(blob)
        e['extracted'] = str(fp.relative_to(ROOT))
        e['sha256'] = sha256(blob)
        try:
            fi = parse_fdt(blob, 0)
            e['fdt'] = summary(fi)
        except Exception as ex:
            e['fdt_error'] = str(ex)
    return info


def dtb_strings_hits(data: bytes, needles=('DBY', 'W09_VA', 'W09_VB', 'W09_V', 'DBY-W09',
                                           'kona', 'qrd', 'board_name', 'product_name')):
    return {n: data.count(n.encode()) for n in needles}


def main():
    report = {'root': str(ROOT), 'images': {}}

    bootp = BASE / 'boot.img'
    boot = bootp.read_bytes()
    binfo = parse_boot(boot, 'boot')
    report['images']['boot.img'] = binfo
    print(f"[boot] version={binfo['header_version']} page={binfo['page_size']} "
          f"kernel={binfo['kernel_size']} ramdisk={binfo['ramdisk_size']} second={binfo['second_size']} "
          f"dtb={binfo.get('dtb_size')} rec_dtbo={binfo.get('recovery_dtbo_size')}")

    # FDT analysis inside kernel section
    kblob = boot[binfo['layout'][0]['offset']: binfo['layout'][0]['offset'] + binfo['kernel_size']]
    hits = scan_fdt(kblob, 'boot.img/kernel')
    binfo['kernel_fdt_count'] = len(hits)
    binfo['kernel_fdts'] = []
    for k, h in enumerate(hits):
        fp = EXTRACT / 'boot' / ('kernel_fdt%02d.dtb' % k)
        write_fdt(h, kblob, fp, 'kernel fdt')
        binfo['kernel_fdts'].append(summary(h))

    # also scan whole boot image for FDTs outside the kernel section (e.g. appended dtb area)
    whole = scan_fdt(boot, 'boot.img(whole)')
    binfo['whole_image_fdt_offsets'] = [h['offset'] for h in whole]
    binfo['whole_image_fdt_models'] = [h['model'] for h in whole]

    # decode ramdisk + second
    ram = boot[binfo['layout'][1]['offset']: binfo['layout'][1]['offset'] + binfo['ramdisk_size']]
    binfo['ramdisk_decode'] = decode_cpio(ram, 'boot ramdisk')
    sec = boot[binfo['layout'][2]['offset']: binfo['layout'][2]['offset'] + binfo['second_size']]
    binfo['second_decode'] = decode_cpio(sec, 'boot second')
    for item in binfo['layout']:
        blob = boot[item['offset']: item['offset'] + item['size']]
        item['strings'] = dtb_strings_hits(blob)

    # dtbo.img
    dtbo = (BASE / 'dtbo.img').read_bytes()
    dinfo = parse_dtbo(dtbo, 'dtbo')
    report['images']['dtbo.img'] = dinfo
    print(f"[dtbo] format={dinfo['format']} entries={len(dinfo['entries'])}")
    for e in dinfo['entries']:
        f = e.get('fdt', {})
        print(f"  entry{e['index']:02d} off={e['dt_offset']} size={e['dt_size']} id={e.get('id')} "
              f"model={f.get('model')!r} compatible={f.get('compatible')} "
              f"board-id={f.get('qcom,board-id')} board-name={f.get('qcom,board-name')}")
    dinfo['strings_hits_whole_image'] = dtb_strings_hits(dtbo)

    (OUT / 'boot-dtbo-analysis.json').write_text(
        json.dumps(report, ensure_ascii=False, indent=2, default=str), encoding='utf-8')
    print('wrote', OUT / 'boot-dtbo-analysis.json')


if __name__ == '__main__':
    main()

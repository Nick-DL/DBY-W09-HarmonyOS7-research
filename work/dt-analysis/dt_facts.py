#!/usr/bin/env python3
"""Final fact sheet for the DBY-W09 DT/DTBO analysis.

Collects every number/claim used in outputs/dt-analysis/dtb-dtbo-analysis.md:
  * boot.img header v2 fields, section layout, appended DTB region, AVB footer
  * MP_DATA sentinel FDT decode
  * dtbo.img header + 9 entries (BE, 32-byte entry variant) + AVB footer
  * live DT root/rootparam/cmdline facts
  * mapping entry index -> board-id -> DBY variant -> source path -> hashes
Outputs outputs/dt-analysis/dt-facts.json
"""
import hashlib
import json
import pathlib
import struct
import sys

ROOT = pathlib.Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09')
BASE = ROOT / 'outputs/baseline-20261107'
OUT = ROOT / 'outputs/dt-analysis'
EXT = OUT / 'extracted'
BUILD = pathlib.Path('/var/tmp/matepad11-dt-build/dtb')
K = pathlib.Path('/var/tmp/matepad11-kernel4-reference')
sys.path.insert(0, str(ROOT / 'work/dt-analysis'))
import analyze_images as ai  # noqa: E402


def sha(data):
    return hashlib.sha256(data).hexdigest()


def fdt_root(path):
    return ai.parse_fdt(pathlib.Path(path).read_bytes(), 0)


def cstr(v):
    return v.split(b'\0')[0].decode('utf-8', 'replace') if v else None


def hexdump_avb(data, label):
    off = data.rfind(b'AVBf')
    if off < 0:
        return {'label': label, 'found': False}
    # struct AvbFooter: magic[4], version u32 BE, 4 bytes padding, then 3 x u64 BE, reserved
    magic, ver = struct.unpack_from('>4sI', data, off)
    orig, vb_off, vb_size = struct.unpack_from('>QQQ', data, off + 12)
    info = {'label': label, 'found': True, 'footer_offset': off, 'file_size': len(data),
            'version': ver, 'original_image_size': orig, 'vbmeta_offset': vb_off,
            'vbmeta_size': vb_size,
            'vbmeta_magic_at_offset': data[vb_off:vb_off + 4].decode('latin1') if vb_off + 4 <= len(data) else None,
            'footer_hex': data[off:off + 64].hex()}
    return info


def scan_nonzero(blob, start, end):
    nz = [i for i in range(start, min(end, len(blob))) if blob[i]]
    return {'start': start, 'end': end, 'nonzero_bytes': len(nz),
            'first_nonzero': nz[0] if nz else None, 'last_nonzero': nz[-1] if nz else None}


facts = {'generated_by': 'work/dt-analysis/dt_facts.py'}

# ---------------------------------------------------------------- boot.img
boot = (BASE / 'boot.img').read_bytes()
fields = struct.unpack_from('<10I', boot, 8)
names = ('kernel_size', 'kernel_addr', 'ramdisk_size', 'ramdisk_addr', 'second_size',
         'second_addr', 'tags_addr', 'page_size', 'header_version', 'os_version')
bfields = dict(zip(names, fields))
v2 = struct.unpack_from('<IQ', boot, 1660)
bfields['dtb_size'] = v2[0]
bfields['dtb_addr'] = v2[1]
v1 = struct.unpack_from('<IQI', boot, 1632)
bfields['recovery_dtbo_size'] = v1[0]
bfields['recovery_dtbo_offset'] = v1[1]
bfields['header_size'] = v1[2]
page = bfields['page_size']
se = page + ((bfields['kernel_size'] + page - 1) // page) * page + \
     ((bfields['ramdisk_size'] + page - 1) // page) * page + \
     ((bfields['second_size'] + page - 1) // page) * page
footer = hexdump_avb(boot, 'boot.img')
orig = footer['original_image_size']
region = boot[se:orig]
hits = ai.scan_fdt(region, 'boot appended region')
appended = []
for i, h in enumerate(hits):
    raw = region[h['offset']:h['offset'] + h['totalsize']]
    p = EXT / 'boot' / ('appended_fdt%d.dtb' % i)
    p.write_bytes(raw)
    item = {'index': i, 'offset': se + h['offset'], 'size': h['totalsize'],
            'sha256': sha(raw), 'model': h['model'], 'root_props': h['root_props'],
            'compatible': h['compatible'],
            'msm_id_cells': h.get('qcom,msm-id'), 'board_id_cells': h.get('qcom,board-id')}
    t = ai.parse_fdt(raw, 0)
    props = t['tree']['props']
    if 'MP_DATA' in props:
        v = props['MP_DATA']
        item['mp_data_prop'] = {'len': len(v), 'hex': v.hex(),
                                'be_u32': list(struct.unpack('>%dI' % (len(v) // 4), v[:len(v) // 4 * 4])) if len(v) % 4 == 0 else None}
        item['qcom_rtic_id'] = cstr(props.get('qcom,rtic-id'))
    appended.append(item)
facts['boot'] = {
    'file': str(BASE / 'boot.img'), 'size': len(boot), 'sha256': sha(boot),
    'header': bfields, 'cmdline': cstr(boot[64:576]),
    'sections_end': se, 'appended_region': {'start': se, 'end': orig, 'size': orig - se},
    'appended_fdts': appended,
    'header_reserved_nonzero': [scan_nonzero(boot, 1672, 2048), scan_nonzero(boot, 2048, page)],
    'avb': footer,
    'ramdisk': {'compression': 'gzip', 'cpio_entries': ['fstab.qcom', 'system/bin/e2fsck']},
    'kernel_image': {'compression': 'gzip', 'decompressed_size': 57666016,
                     'magic_at_56': 'ARMd', 'fdt_inside_decompressed_Image': 0},
}

# the 4.3 official package boot.img (same DT region?)
fw = pathlib.Path('/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/boot.img')
fw_info = {'file': str(fw), 'exists': fw.is_file()}
if fw.is_file():
    fwb = fw.read_bytes()
    f = struct.unpack_from('<10I', fwb, 8)
    ff = dict(zip(names, f))
    fw_se = ff['page_size'] + ((ff['kernel_size'] + ff['page_size'] - 1) // ff['page_size']) * ff['page_size'] + \
        ((ff['ramdisk_size'] + ff['page_size'] - 1) // ff['page_size']) * ff['page_size']
    fw_footer = hexdump_avb(fwb, '4.3-package boot.img')
    fw_region = fwb[fw_se:fw_footer['original_image_size']]
    fw_hits = ai.scan_fdt(fw_region, '4.3 fw boot appended')
    fw_info.update({'size': len(fwb), 'sha256': sha(fwb), 'header': ff, 'sections_end': fw_se,
                    'avb': fw_footer,
                    'appended_fdts': [{'offset': fw_se + h['offset'], 'size': h['totalsize'],
                                       'model': h['model'],
                                       'sha256': sha(fw_region[h['offset']:h['offset'] + h['totalsize']])}
                                      for h in fw_hits]})
facts['boot_4_3_package'] = fw_info

# ---------------------------------------------------------------- dtbo.img
dtbo = (BASE / 'dtbo.img').read_bytes()
dinfo = ai.parse_dtbo(dtbo, 'dtbo')
mapping = []
variant_src = {}
for d in sorted((K / 'arch/arm64/boot/dts/vendor/qcom/kona/DBY').glob('W09_V*')):
    variant_src[d.name] = str(d / 'overlay.dts')
compiled = {}
for f in sorted(BUILD.glob('DBY_W09_V*_overlay.dtbo')):
    t = fdt_root(f)
    bid = struct.unpack('>2I', t['tree']['props']['qcom,board-id'])
    compiled[bid] = {'variant': f.name[len('DBY_'):-len('_overlay.dtbo')],
                     'path': str(f), 'size': f.stat().st_size, 'sha256': sha(f.read_bytes())}
for e in dinfo['entries']:
    ep = EXT / 'dtbo' / ('entry%02d.dtb' % e['index'])
    t = fdt_root(ep)
    props = t['tree']['props']
    bid = struct.unpack('>2I', props['qcom,board-id'])
    rp = None
    for c in t['tree']['children']:
        if c['name'] == 'rootparam':  # not present at root level, kept for safety
            rp = c
    c = compiled.get(bid)
    mapping.append({'index': e['index'], 'id': e['id'], 'rev': e['rev'],
                    'dt_size': e['dt_size'], 'dt_offset': e['dt_offset'],
                    'sha256': sha(ep.read_bytes()),
                    'model': t['model'], 'compatible': t['compatible'],
                    'board_id_cells': list(bid),
                    'variant': c['variant'] if c else None,
                    'source': variant_src.get(c['variant']) if c else None,
                    'compiled_size': c['size'] if c else None,
                    'compiled_sha256': c['sha256'] if c else None,
                    'compiled_size_delta': e['dt_size'] - c['size'] if c else None})
facts['dtbo'] = {
    'file': str(BASE / 'dtbo.img'), 'size': len(dtbo), 'sha256': sha(dtbo),
    'header': {k: dinfo.get(k) for k in ('format', 'magic', 'total_size', 'header_size',
                                         'entry_size', 'entry_count', 'entries_offset',
                                         'page_size', 'version')},
    'entries': mapping,
    'avb': hexdump_avb(dtbo, 'dtbo.img'),
    'string_hits': {'DBY': dtbo.count(b'DBY'), 'W09_VD': dtbo.count(b'W09_VD'),
                    'W09_VA': dtbo.count(b'W09_VA'), 'DBY-W09': dtbo.count(b'DBY-W09')},
    'declared_total_vs_sum': {'header_total_size': dinfo.get('total_size'),
                              'entries_sum': sum(e['dt_size'] for e in dinfo['entries']),
                              'header_plus_entries_sum': 32 + 9 * 32 + sum(e['dt_size'] for e in dinfo['entries'])},
}
# 4.3 package dtbo identical?
fwdtbo = pathlib.Path('/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/dtbo.img')
facts['dtbo']['package_4_3_identical'] = fwdtbo.is_file() and sha(fwdtbo.read_bytes()) == facts['dtbo']['sha256']

# ---------------------------------------------------------------- live DT
live = fdt_root(EXT / 'live.dtb')
lp = live['tree']['props']
rootparam = None
for c in live['tree']['children']:
    if c['name'] == 'rootparam':
        rootparam = {k: cstr(v) for k, v in c['props'].items()}
chosen = None
for c in live['tree']['children']:
    if c['name'] == 'chosen':
        chosen = {k: cstr(v) for k, v in c['props'].items()}
bootargs = chosen['bootargs'] if chosen else ''
facts['live'] = {
    'dtb_sha256': sha((EXT / 'live.dtb').read_bytes()),
    'model': cstr(lp.get('model')),
    'compatible': [x.decode() for x in lp['compatible'].split(b'\0') if x],
    'qcom_msm_id': list(struct.unpack('>2I', lp['qcom,msm-id'])),
    'qcom_board_id': list(struct.unpack('>2I', lp['qcom,board-id'])),
    'rootparam': rootparam,
    'bootargs_has_dtbo_idx': 'androidboot.dtbo_idx=2' in bootargs,
    'bootargs': bootargs,
    'initrd': {'start': chosen.get('linux,initrd-start'), 'end': chosen.get('linux,initrd-end')},
    'node_count': len(live['children']),
}

# ---------------------------------------------------------------- compiled artifacts
facts['compiled'] = {
    'build_dir': str(BUILD),
    'base_dtb_byte_identical_to_boot': {
        'kona-v2.1.dtb': sha((BUILD / 'kona-v2.1.dtb').read_bytes()) ==
                          sha((EXT / 'boot/appended_fdt0.dtb').read_bytes()),
        'kona-v2.dtb': sha((BUILD / 'kona-v2.dtb').read_bytes()) ==
                       sha((EXT / 'boot/appended_fdt1.dtb').read_bytes()),
        'kona.dtb': sha((BUILD / 'kona.dtb').read_bytes()) ==
                    sha((EXT / 'boot/appended_fdt2.dtb').read_bytes()),
    },
    'toolchain': {
        'kernel_dtc': 'DTC 1.4.6-g84e414b0 (built from scripts/dtc in the O= dir)',
        'system_dtc': 'DTC 1.7.2 (Ubuntu device-tree-compiler)',
        'clang': 'Ubuntu clang 21.1.8',
        'base_dtb_dtc': 'kernel dtc 1.4.6 (system dtc produces byte-identical output)',
        'overlay_dtc': 'system dtc 1.7.2 (kernel dtc 1.4.6 emits 76 extra root-target fragments '
                       'and does not match the shipped dtbo entries)',
    },
    'artifacts': {f.name: {'size': f.stat().st_size, 'sha256': sha(f.read_bytes())}
                  for f in sorted(list(BUILD.glob('*.dtb')) + list(BUILD.glob('*.dtbo')))},
}

# ---------------------------------------------------------------- known deltas
facts['known_source_deltas_compiled_vs_shipped'] = {
    'note': 'reference tree (dby-w09-4.0) overlay sources are ~3 tuning properties older than the '
            'firmware 4.3 dtbo.img; all node sets/board ids are identical',
    'items': [
        {'path': '/huawei_batt_soh', 'props': ['ocv_para_10degree', 'ocv_para_25degree',
                                               'ocv_para_40degree', 'iscd', 'iscd_ocv_temp_para'],
         'shipped': 'present (battery OCV tables / ISCD config)', 'compiled': 'absent'},
        {'path': '/soc/i2c@98c000/mt5727_aux@2B', 'props': ['tx_min_fop', 'tx_ploss_th0'],
         'shipped': 'present (wireless-charging tuning)', 'compiled': 'absent'},
        {'path': '/soc/spi@880000/huawei_thp@10/thp_pen_input_dev', 'props': ['max_pressure'],
         'shipped': '16384', 'compiled': '4096'},
    ],
}

(OUT / 'dt-facts.json').write_text(json.dumps(facts, ensure_ascii=False, indent=2), encoding='utf-8')
print(json.dumps({k: (v if k != 'boot' else {'header': v['header'], 'sections_end': v['sections_end'],
                                             'appended': [(a['offset'], a['size'], a['model']) for a in v['appended_fdts']],
                                             'avb': v['avb']})
                  for k, v in facts.items() if k in ('boot', 'dtbo', 'live', 'compiled')},
                 ensure_ascii=False, indent=1)[:8000])

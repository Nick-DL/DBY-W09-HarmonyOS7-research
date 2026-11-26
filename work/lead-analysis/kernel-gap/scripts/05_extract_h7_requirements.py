#!/usr/bin/env python3
"""Extract H7 userspace kernel-interface requirements from the WKI-W10 donor.

Scans H7 binaries/libraries/config files for /dev, /proc, /sys path strings and
kernel filesystem-type tokens, aggregates them, and writes JSON/TSV evidence.
Read-only; no device access.
"""
import json
import os
import re
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

OUT = Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-gap/data')
OUT.mkdir(parents=True, exist_ok=True)

BIN_ROOTS = [
    '/var/tmp/w10sys/system/bin',
    '/var/tmp/w10sys/system/lib64',
    '/var/tmp/w10sys/system/lib',
    '/var/tmp/w10mnt-vendor/bin',
    '/var/tmp/w10mnt-vendor/lib64',
    '/var/tmp/w10mnt-vendor/lib',
    '/var/tmp/w10mnt-chip_prod',
    '/var/tmp/w10mnt-sys_prod',
]
CFG_ROOTS = [
    '/var/tmp/w10sys/system/etc',
    '/var/tmp/w10mnt-vendor/etc',
    '/var/tmp/w10mnt-chip_prod',
    '/var/tmp/w10mnt-sys_prod',
]
PATH_RE = re.compile(rb'/(?:dev|proc|sys)/[A-Za-z0-9_@./:+-]{1,120}')
FS_TOKENS = [b'binderfs', b'binder', b'selinuxfs', b'configfs', b'functionfs', b'debugfs',
             b'tracefs', b'cgroup2', b'cgroup', b'tmpfs', b'devtmpfs', b'erofs', b'hmfs',
             b'f2fs', b'ext4', b'overlay', b'fuse', b'fusectl', b'pstore', b'bpf', b'mqueue',
             b'hugetlbfs', b'ramfs', b'devpts', b'securityfs', b'efivarfs', b'cifs', b'incremental-fs']
MAX_SCAN = 80 * 1024 * 1024


def strings(path):
    try:
        with open(path, 'rb') as f:
            data = f.read()
    except OSError:
        return b''
    return data


def text_paths(data):
    out = set()
    for m in PATH_RE.finditer(data):
        s = m.group(0).decode('latin1')
        s = s.rstrip('.')
        out.add(s)
    return out


def main():
    path_owner = defaultdict(lambda: {'count': 0, 'owners': []})
    fstype_owner = defaultdict(lambda: {'count': 0, 'owners': []})
    scanned = []
    for root in BIN_ROOTS:
        if not os.path.isdir(root):
            continue
        for dirpath, _dirs, files in os.walk(root):
            for fn in files:
                p = os.path.join(dirpath, fn)
                try:
                    sz = os.path.getsize(p)
                except OSError:
                    continue
                if sz < 1024 or sz > MAX_SCAN:
                    continue
                if os.path.islink(p):
                    continue
                data = strings(p)
                if not data:
                    continue
                scanned.append(p)
                rel = p.replace('/var/tmp/', '')
                for sp in text_paths(data):
                    ent = path_owner[sp]
                    ent['count'] += 1
                    if len(ent['owners']) < 5:
                        ent['owners'].append(rel)
                for tok in FS_TOKENS:
                    if tok in data:
                        ent = fstype_owner[tok.decode()]
                        ent['count'] += data.count(tok)
                        if len(ent['owners']) < 8:
                            ent['owners'].append(rel)
    # config/text files
    cfg_hits = defaultdict(set)
    cfg_files = []
    for root in CFG_ROOTS:
        if not os.path.isdir(root):
            continue
        for dirpath, _dirs, files in os.walk(root):
            for fn in files:
                if not fn.endswith(('.cfg', '.config', '.conf', '.para', '.ini', '.rc')):
                    continue
                p = os.path.join(dirpath, fn)
                try:
                    data = open(p, 'rb').read()
                except OSError:
                    continue
                if len(data) > 2 * 1024 * 1024:
                    continue
                cfg_files.append(p)
                for sp in text_paths(data):
                    cfg_hits[sp].add(p.replace('/var/tmp/', ''))
    # merge config hits into path_owner
    for sp, files in cfg_hits.items():
        ent = path_owner[sp]
        ent['cfg_owners'] = sorted(files)[:10]
    out = {
        'scanned_binary_files': len(scanned),
        'scanned_config_files': len(cfg_files),
        'paths': {k: v for k, v in sorted(path_owner.items())},
        'fs_tokens': {k: v for k, v in sorted(fstype_owner.items())},
    }
    (OUT / 'h7-path-requirements.json').write_text(json.dumps(out, indent=1, sort_keys=True) + '\n')
    with open(OUT / 'h7-path-requirements.tsv', 'w') as f:
        f.write('path\tbin_count\towners\tcfg_owners\n')
        for k, v in sorted(path_owner.items()):
            f.write(f"{k}\t{v['count']}\t{','.join(v.get('owners', []))}\t{','.join(v.get('cfg_owners', []))}\n")
    print(f"scanned {len(scanned)} binaries, {len(cfg_files)} configs")
    print(f"distinct paths: {len(path_owner)}")
    print('top paths:')
    for k, v in sorted(path_owner.items(), key=lambda kv: -kv[1]['count'])[:25]:
        print(f"  {v['count']:4d} {k}  [{','.join(v.get('owners', [])[:2])}]")
    print('fs tokens:')
    for k, v in sorted(fstype_owner.items(), key=lambda kv: -kv[1]['count']):
        print(f"  {v['count']:5d} {k}")


if __name__ == '__main__':
    main()

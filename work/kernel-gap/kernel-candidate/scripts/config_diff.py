#!/usr/bin/env python3
"""Diff the candidate kernel .config against the device /proc/config.gz snapshot."""
import json
import sys
from pathlib import Path


def parse(p):
    d = {}
    for ln in Path(p).read_text(errors='replace').splitlines():
        if ln.startswith('CONFIG_') and '=' in ln:
            k, v = ln.split('=', 1)
            d[k] = v
        elif ln.startswith('# CONFIG_') and ln.endswith(' is not set'):
            d[ln[2:-11]] = 'n'
    return d


dev = parse(sys.argv[1])
cand = parse(sys.argv[2])
keys = sorted(set(dev) | set(cand))
diffs = []
for k in keys:
    a, b = dev.get(k), cand.get(k)
    if a != b:
        diffs.append({'symbol': k, 'device': a, 'candidate': b})
key_symbols = ['CONFIG_ANDROID_BINDERFS', 'CONFIG_ANDROID_BINDER_IPC', 'CONFIG_BINDER_SENDER_INFO',
               'CONFIG_ACCESS_TOKENID', 'CONFIG_CGROUP_PIDS', 'CONFIG_CGROUP_DEVICE',
               'CONFIG_EROFS_FS', 'CONFIG_HW_F2FS_FS', 'CONFIG_HMDFS_FS', 'CONFIG_ION',
               'CONFIG_QCOM_KGSL', 'CONFIG_DRM', 'CONFIG_DRM_FBDEV_EMULATION',
               'CONFIG_MODULE_SIG_FORCE', 'CONFIG_LOCALVERSION', 'CONFIG_PSI',
               'CONFIG_DMA_SHARED_BUFFER', 'CONFIG_FS_VERITY', 'CONFIG_SECURITY_SELINUX',
               'CONFIG_WATCHDOG', 'CONFIG_USER_NS', 'CONFIG_PID_NS', 'CONFIG_BPF_SYSCALL',
               'CONFIG_KEYS', 'CONFIG_FS_ENCRYPTION', 'CONFIG_OVERLAY_FS', 'CONFIG_TMPFS',
               'CONFIG_EXT4_FS', 'CONFIG_DM_VERITY', 'CONFIG_UHID', 'CONFIG_FUSE_FS',
               'CONFIG_ASHMEM', 'CONFIG_INPUT_EVDEV', 'CONFIG_SECCOMP_FILTER']
report = {
    'device_config': sys.argv[1], 'candidate_config': sys.argv[2],
    'device_symbols': len(dev), 'candidate_symbols': len(cand),
    'diff_count': len(diffs), 'diffs': diffs,
    'key_symbols': {k: {'device': dev.get(k), 'candidate': cand.get(k)}
                    for k in key_symbols},
}
out = Path(sys.argv[3])
out.write_text(json.dumps(report, indent=1))
print(f"config diff: {len(diffs)} changed of {len(keys)} symbols -> {out}")
for d in diffs:
    if d['symbol'] in key_symbols:
        print('  ', d['symbol'], ':', d['device'], '->', d['candidate'])

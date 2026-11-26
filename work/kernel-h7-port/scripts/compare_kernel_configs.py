#!/usr/bin/env python3
"""Compare kernel configs for the DBY-W09 bootability report.

Inputs (all read-only):
  outputs/baseline-20261107/kernel.config          (device /proc/config.gz)
  outputs/kernel-compilecheck-20261107/kernel.config (Lead's first-test image)
  $BUILD/.config                                    (this port's build)
Output: config-comparison.json + human summary on stdout.
"""
import json
import os
import sys
from pathlib import Path

ROOT = Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09')
BASE = ROOT / 'outputs/baseline-20261107/kernel.config'
COMPILE = ROOT / 'outputs/kernel-compilecheck-20261107/kernel.config'
BUILD = Path(os.environ.get('H7_BUILD', '/var/tmp/matepad11-kernel4-h7build/.config'))
OUT = ROOT / 'outputs/kernel-h7-port/config-comparison.json'


def parse(p):
    d = {}
    for ln in Path(p).read_text(errors='replace').splitlines():
        if ln.startswith('CONFIG_') and '=' in ln:
            k, v = ln.split('=', 1)
            d[k] = v
        elif ln.startswith('# CONFIG_') and ln.endswith(' is not set'):
            d[ln[2:-11]] = 'n'
    return d


base = parse(BASE)
comp = parse(COMPILE)
build = parse(BUILD) if BUILD.exists() else {}

INTERFACE = [
    'CONFIG_ACCESS_TOKENID', 'CONFIG_BINDER_SENDER_INFO', 'CONFIG_ANDROID_BINDERFS',
    'CONFIG_ANDROID_BINDER_IPC', 'CONFIG_FS_VERITY', 'CONFIG_FS_VERITY_BUILTIN_SIGNATURES',
    'CONFIG_EROFS_FS', 'CONFIG_EROFS_FS_HUAWEI_EXTENSION', 'CONFIG_PID_NS',
    'CONFIG_USER_NS', 'CONFIG_DEVTMPFS', 'CONFIG_DRM_MSM', 'CONFIG_QCOM_KGSL',
    'CONFIG_MODULE_SIG', 'CONFIG_MODULE_SIG_FORCE', 'CONFIG_MODULE_SIG_ALL',
    'CONFIG_MODVERSIONS', 'CONFIG_MODULE_FORCE_LOAD', 'CONFIG_LOCALVERSION',
    'CONFIG_CRYPTO_ECDSA', 'CONFIG_CRYPTO_ECC', 'CONFIG_CRYPTO_ECDH',
    'CONFIG_SYSTEM_TRUSTED_KEYRING', 'CONFIG_SECONDARY_TRUSTED_KEYRING',
    'CONFIG_PANIC_ON_REFCOUNT_ERROR', 'CONFIG_ARM64', 'CONFIG_SMP', 'CONFIG_PREEMPT',
    'CONFIG_CLANG_VERSION', 'CONFIG_FS_ENCRYPTION', 'CONFIG_DMABUF_HEAPS',
]


def diff(a, b, keys=None):
    out = {}
    keys = keys or set(a) | set(b)
    for k in sorted(keys):
        va, vb = a.get(k, 'ABSENT'), b.get(k, 'ABSENT')
        if va != vb:
            out[k] = {'from': va, 'to': vb}
    return out


res = {
    'device_config': str(BASE),
    'compilecheck_config': str(COMPILE),
    'port_build_config': str(BUILD),
    'interface_symbols': {k: {'device': base.get(k, 'ABSENT'),
                              'compilecheck': comp.get(k, 'ABSENT'),
                              'port_build': build.get(k, 'ABSENT')}
                          for k in INTERFACE},
    'compilecheck_vs_device': diff(base, comp),
    'port_vs_device': diff(base, build) if build else {},
    'device_only_symbols_dropped_by_source_kconfig': sorted(
        set(base) - set(build)) if build else [],
}
OUT.parent.mkdir(parents=True, exist_ok=True)
OUT.write_text(json.dumps(res, indent=1, sort_keys=True) + '\n')

print('=== interface symbols ===')
for k in INTERFACE:
    v = res['interface_symbols'][k]
    print(f"{k:48s} device={v['device']:>8s} compilecheck={v['compilecheck']:>8s} port={v['port_build']:>8s}")
print(f"\nfiled {OUT}")
print(f"compilecheck_vs_device: {len(res['compilecheck_vs_device'])} symbols differ")
print(f"port_vs_device: {len(res['port_vs_device'])} symbols differ")
print(f"device symbols absent in port build: {len(res['device_only_symbols_dropped_by_source_kconfig'])}")

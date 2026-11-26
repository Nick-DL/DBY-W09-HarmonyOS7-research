#!/usr/bin/env python3
"""Reduce the H7 path extraction to kernel-relevant node families and check the
specific interfaces called out by the Lead (watchdog/DRM/dma_heap/binder/...).
"""
import json
import re
from pathlib import Path

BASE = Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-gap')
data = json.loads((BASE / 'data/h7-path-requirements.json').read_text())
paths = data['paths']
fs_tokens = data['fs_tokens']

TOP_KEYWORDS = {
    'watchdog', 'power_watchdog', 'hw_shutdown_watchdog', 'hungtask', 'dma_heap',
    'ion', 'ashmem', 'hvb', 'pstore', 'pmsg', 'binder', 'kgsl', 'mali', 'drm',
    'dma_buf', 'uhid', 'uinput', 'access_token', 'selinux', 'cgroup', 'memfd',
    'hdf', 'mmz', 'dpu', 'gfx', 'fb0', 'graphics', 'nve', 'oeminfo', 'uevent',
    'kmsg', 'console', 'fuse', 'media', 'video', 'snd', 'vl42', 'v4l', 'mpp',
    'rga', 'jpeg', 'vdec', 'venc', 'isp', 'iomcu', 'sensor', 'wifi', 'bt',
    'usb', 'rtc', 'tty', 'loop', 'block', 'bpf', 'perf', 'uprobe', 'devfreq',
    'thermal', 'cpufreq', 'power', 'gpio', 'i2c', 'spi', 'uart', 'adsp', 'dsp',
    'slimbus', 'soundtrigger', 'key', 'random', 'tun', 'ppp', 'wlan', 'net',
}
NODE_RE = re.compile(r'^/dev/([A-Za-z0-9_.*+-]+)')

# 1) device node families from /dev paths (binary + config evidence)
devs = {}
for p, meta in paths.items():
    m = NODE_RE.match(p)
    if not m:
        continue
    fam = m.group(1)
    fam = re.sub(r'\d+', '#', fam)
    fam = re.sub(r'[A-Za-z]#', '#', fam) if fam.startswith(('event', 'video', 'media', 'v4l')) else fam
    e = devs.setdefault(fam, {'count': 0, 'bin_owners': set(), 'cfg_owners': set(), 'paths': set()})
    e['count'] += meta.get('count', 0)
    e['bin_owners'].update(meta.get('owners', []))
    e['cfg_owners'].update(meta.get('cfg_owners', []))
    e['paths'].add(p)

# 2) sysfs/proc families with keywords
def collect(prefix):
    out = {}
    for p, meta in paths.items():
        if not p.startswith(prefix):
            continue
        parts = p[len(prefix):].split('/')
        key = parts[0] if parts and parts[0] else '/'
        out.setdefault(key, {'count': 0, 'owners': set(), 'paths': set()})
        out[key]['count'] += meta.get('count', 0)
        out[key]['owners'].update(meta.get('owners', []))
        out[key]['paths'].add(p)
    return out


sys_kernel = {k: {'count': v['count'], 'paths': sorted(v['paths'])[:6]}
              for k, v in collect('/sys/kernel/').items()}
sys_class = {k: {'count': v['count'], 'paths': sorted(v['paths'])[:6]}
             for k, v in collect('/sys/class/').items()}
sys_fs = {k: {'count': v['count'], 'paths': sorted(v['paths'])[:6]}
          for k, v in collect('/sys/fs/').items()}
proc = {k: {'count': v['count'], 'paths': sorted(v['paths'])[:4]}
        for k, v in collect('/proc/').items()}

# 3) targeted keyword hits among all path strings
kw_hits = {}
for p, meta in paths.items():
    for kw in TOP_KEYWORDS:
        if kw in p.lower():
            kw_hits.setdefault(kw, []).append((p, meta.get('count', 0),
                                               meta.get('owners', [])[:3]))


def dump(name, obj):
    (BASE / 'data' / name).write_text(json.dumps(obj, indent=1, sort_keys=True) + '\n')


devs_out = {k: {'count': v['count'], 'bin_owners': sorted(v['bin_owners'])[:5],
                'cfg_owners': sorted(v['cfg_owners'])[:5],
                'paths': sorted(v['paths'])[:6]}
            for k, v in sorted(devs.items(), key=lambda kv: -kv[1]['count'])}
dump('h7-dev-node-families.json', devs_out)
dump('h7-sys-proc-families.json', {
    'sys_kernel': sys_kernel, 'sys_class': sys_class, 'sys_fs': sys_fs, 'proc': proc,
    'keyword_hits': {k: v[:8] for k, v in kw_hits.items()},
})

lines = ['# H7 kernel-facing node families (from WKI-W10 binaries+configs)', '']
lines.append('## /dev families (count = number of referencing files)')
for k, v in sorted(devs_out.items(), key=lambda kv: -kv[1]['count']):
    owners = ','.join(Path(o).name for o in v['bin_owners'][:2])
    cfgs = ','.join(Path(o).name for o in v['cfg_owners'][:2])
    lines.append(f"- /dev/{k}  count={v['count']}  bin=[{owners}] cfg=[{cfgs}]")
lines.append('')
lines.append('## /sys/kernel entries')
for k, v in sorted(sys_kernel.items(), key=lambda kv: -kv[1]['count']):
    lines.append(f"- /sys/kernel/{k}  count={v['count']}")
lines.append('')
lines.append('## /sys/fs entries')
for k, v in sorted(sys_fs.items(), key=lambda kv: -kv[1]['count']):
    lines.append(f"- /sys/fs/{k}  count={v['count']}")
lines.append('')
lines.append('## /sys/class entries (top 40)')
for k, v in sorted(sys_class.items(), key=lambda kv: -kv[1]['count'])[:40]:
    lines.append(f"- /sys/class/{k}  count={v['count']}")
lines.append('')
lines.append('## keyword hits (sample)')
for kw in sorted(kw_hits):
    hits = sorted(kw_hits[kw], key=lambda x: -x[1])[:3]
    lines.append(f"- {kw}: " + ', '.join(f"{p}({c})" for p, c, _ in hits))
lines.append('')
lines.append('## fs tokens referenced by H7 binaries')
for k, v in sorted(fs_tokens.items(), key=lambda kv: -kv[1]['count']):
    lines.append(f"- {k}: count={v['count']} owners={','.join(Path(o).name for o in v['owners'][:4])}")
(BASE / 'data/h7-requirements-summary.md').write_text('\n'.join(lines) + '\n')
print('\n'.join(lines[:120]))

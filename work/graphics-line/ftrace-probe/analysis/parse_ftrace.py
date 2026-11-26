#!/usr/bin/env python3
"""Parse DBY ftrace/uprobe forensic dumps produced by ftrace_probe_section.h.

Inputs (as pulled from /cache/h7-bringup/):
  ftrace-last.txt.1  (older rotated window, optional)
  ftrace-last.txt    (most recent window; rotation keeps <= ~2.5MB)
  kmsg-tail.txt(.1)  (optional kernel log tail)

Usage:
  python3 parse_ftrace.py <dir-or-ftrace-file> [--out outdir] [--pid N] [--last-n 200]

Outputs:
  stdout report + <outdir>/ftrace-summary.txt and ftrace-summary.json
"""
import argparse
import json
import os
import re
from collections import Counter

# ---- aarch64 syscall numbers (subset we care about) ----
SYSCALLS = {
    29: 'ioctl', 56: 'openat', 57: 'close', 62: 'lseek', 63: 'read', 64: 'write',
    78: 'readlinkat', 101: 'nanosleep', 215: 'munmap', 216: 'mremap',
    220: 'clone', 221: 'execve', 222: 'mmap', 226: 'mprotect', 231: 'exit_group',
    35: 'unlinkat', 34: 'mkdirat', 40: 'mount', 61: 'getdents64', 82: 'fsync',
    99: 'set_robust_list', 129: 'kill', 131: 'tgkill', 281: 'socketpair',
    198: 'socket', 200: 'bind', 203: 'connect', 206: 'sendto', 207: 'recvfrom',
    279: 'memfd_create', 434: 'pidfd_open', 425: 'io_uring_setup',
}
OPEN_FLAGS = {
    0x0: 'O_RDONLY', 0x1: 'O_WRONLY', 0x2: 'O_RDWR', 0x40: 'O_CREAT',
    0x80: 'O_EXCL', 0x100: 'O_NOCTTY', 0x200: 'O_TRUNC', 0x400: 'O_APPEND',
    0x800: 'O_NONBLOCK', 0x10000: 'O_DIRECTORY', 0x20000: 'O_NOFOLLOW',
    0x80000: 'O_CLOEXEC', 0x200000: 'O_NOATIME',
}
MMAP_PROT = {0x1: 'PROT_READ', 0x2: 'PROT_WRITE', 0x4: 'PROT_EXEC', 0x8: 'PROT_SEM'}
MMAP_FLAGS = {0x1: 'MAP_SHARED', 0x2: 'MAP_PRIVATE', 0x10: 'MAP_FIXED',
              0x20: 'MAP_ANONYMOUS', 0x40: 'MAP_32BIT', 0x100: 'MAP_GROWSDOWN',
              0x800: 'MAP_DENYWRITE', 0x1000: 'MAP_EXECUTABLE', 0x8000: 'MAP_POPULATE'}

# H7 graphics private ioctl numbers recovered in task-20 (Maleoon / DPU / etc.)
H7_PRIVATE = {
    0x40045402: 'Maleoon/Huawei private ioctl 0x40045402 (_IOW 4, magic 0x54)',
    0xc01ccc01: 'Maleoon/Huawei private ioctl 0xc01ccc01 (_IOWR 28, magic 0xcc, nr1)',
    0x40505007: 'Maleoon/Huawei private ioctl 0x40505007 (_IOW 80, magic 0x50, nr7)',
    0x40087819: 'Maleoon/Huawei private ioctl 0x40087819 (_IOW 8, magic 0x78, nr0x19)',
    0x80044601: 'Maleoon/fb raw ioctl 0x80044601 (magic F nr1)',
}
# standard Linux ioctl families (magic byte -> driver/path guess)
MAGIC = {
    0x64: ('d', 'DRM (msm_drm / techpack display)'),
    0x09: ('\\x09', 'KGSL (Adreno)'),
    0x69: ('i', 'ION (msm_ion)'),
    0x3e: ('>', 'sync_file / dma-fence'),
    0x61: ('a', 'adsprpc'),
    0x62: ('b', 'binder'),
    0x48: ('H', 'dma-buf heaps (absent in DBY 4.19)'),
    0x46: ('F', 'fbdev (msm_drm fb0)'),
    0x63: ('c', 'rtc/configfs?'),
    0x54: ('T', 'Huawei TEE/private'),
    0x44: ('D', 'Huawei DPU private (Kirin display VDI)'),
    0xcc: ('\\xcc', 'Huawei private (Maleoon?)'),
    0x50: ('P', 'Huawei private (perf?)'),
    0x78: ('x', 'Huawei private (xengine/Maleoon?)'),
}


def decode_ioctl(cmd):
    if cmd in H7_PRIVATE:
        return H7_PRIVATE[cmd]
    if cmd in (0x4600, 0x4601, 0x4602, 0x4611):
        return {0x4600: 'FBIOGET_VSCREENINFO', 0x4601: 'FBIOPUT_VSCREENINFO',
                0x4602: 'FBIOGET_FSCREENINFO', 0x4611: 'FBIOBLANK'}[cmd]
    direction = (cmd >> 30) & 3
    size = (cmd >> 16) & 0x3FFF
    magic = (cmd >> 8) & 0xFF
    nr = cmd & 0xFF
    ch, driver = MAGIC.get(magic, (f'\\x{magic:02x}', 'unknown'))
    d = {0: 'none', 1: '_IOW', 2: '_IOR', 3: '_IOWR'}[direction]
    return f'{d} magic=0x{magic:02x}({ch}) nr=0x{nr:02x} size={size} -> {driver}'


def decode_syscall(nr):
    return SYSCALLS.get(nr, f'syscall#{nr}')


def decode_flags(v, table):
    if v == 0:
        return '0'
    out = []
    for bit, name in sorted(table.items()):
        if v & bit:
            out.append(name)
    return '|'.join(out) if out else hex(v)


LINE_RE = re.compile(
    r'^\s*(?P<comm>.+?)-(?P<pid>\d+)\s+\[(?P<cpu>\d+)\]\s+(?P<flags>\S+)\s+'
    r'(?P<ts>\d+\.\d+):\s+(?P<event>[A-Za-z0-9_]+):\s*(?P<rest>.*)$')
FIELD_RE = re.compile(r'([A-Za-z_][A-Za-z0-9_]*)=((?:0x[0-9a-fA-F]+)|-?\d+|\(fault\)|\S+)')


def parse_val(v):
    try:
        return int(v, 16) if v.lower().startswith('0x') else int(v, 10)
    except ValueError:
        return None


def fmt_event(ev):
    rest = ev['rest'].strip()
    fields = {k: parse_val(v) for k, v in FIELD_RE.findall(rest)}
    note = ''
    name = ev['event']
    if name == 'ft_ioctl':
        req = fields.get('req') or 0
        note = f"ioctl fd={fields.get('fd')} req={req:#x} arg={fields.get('arg')} :: {decode_ioctl(req)}"
    elif name in ('ft_openat', 'ft_open'):
        fl = fields.get('flags') or 0
        note = f"open path_ptr={fields.get('path')} flags={fl:#x}({decode_flags(fl, OPEN_FLAGS)})"
    elif name == 'ft_mmap':
        note = (f"mmap len={fields.get('len')} prot={decode_flags(fields.get('prot') or 0, MMAP_PROT)} "
                f"flags={decode_flags(fields.get('flags') or 0, MMAP_FLAGS)} fd={fields.get('fd')} off={fields.get('off')}")
    elif name == 'ft_write':
        note = f"write fd={fields.get('fd')} count={fields.get('count')}"
    elif name == 'ft_syscall':
        nr = fields.get('nr') or -1
        note = f"syscall {decode_syscall(nr)} (#{nr}) a0={fields.get('a0')} a1={fields.get('a1')} a2={fields.get('a2')}"
    elif name.startswith('ft_egl') or name.startswith('ft_mal'):
        note = 'EGL/Maleoon: ' + rest
    elif name == 'tracing_mark_write':
        note = 'MARK ' + rest
    elif name == 'sched_process_exit':
        note = 'process exit ' + rest
    elif name == 'signal_generate':
        note = 'signal ' + rest
    else:
        note = rest[:160]
    return f"[{ev['ts']}] pid={ev['pid']} {ev['comm']} {ev['event']}: {note}"


def load_lines(paths):
    events = []
    for p in paths:
        if not os.path.exists(p):
            continue
        with open(p, errors='replace') as f:
            for line in f:
                m = LINE_RE.match(line.rstrip('\n'))
                if not m:
                    continue
                events.append({'comm': m.group('comm').strip(), 'pid': int(m.group('pid')),
                               'ts': float(m.group('ts')), 'event': m.group('event'),
                               'rest': m.group('rest'), 'src': os.path.basename(p)})
    return events


def kmsg_report(paths):
    lines = []
    for p in paths:
        if not os.path.exists(p):
            continue
        with open(p, errors='replace') as f:
            lines += [ln.rstrip('\n') for ln in f]
    kw = re.compile(r'panic|Oops|BUG:|Unable to handle|Internal error|Call trace|'
                    r'PC is at|sde|msm_drm|drm_|kgsl|ion_|binder|underrun|watchdog|'
                    r'hung|reset|Fault|fault|BUG|WARNING', re.I)
    hits = [ln for ln in lines if kw.search(ln)]
    return lines, hits


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('path', help='directory or ftrace-last.txt')
    ap.add_argument('--out', default=None)
    ap.add_argument('--pid', type=int, default=None)
    ap.add_argument('--last-n', type=int, default=200)
    a = ap.parse_args()

    if os.path.isdir(a.path):
        d = a.path
        trace_paths = [os.path.join(d, 'ftrace-last.txt.1'), os.path.join(d, 'ftrace-last.txt')]
        kmsg_paths = [os.path.join(d, 'kmsg-tail.txt.1'), os.path.join(d, 'kmsg-tail.txt')]
    else:
        d = os.path.dirname(a.path) or '.'
        trace_paths = [a.path]
        kmsg_paths = [os.path.join(d, 'kmsg-tail.txt.1'), os.path.join(d, 'kmsg-tail.txt')]

    events = load_lines(trace_paths)
    if not events:
        print('NO FTRACE EVENTS PARSED from', trace_paths)
        return 1
    # choose tracked pid: explicit > most ft_* events > most events
    pids = Counter(e['pid'] for e in events)
    ft_pids = Counter(e['pid'] for e in events if e['event'].startswith('ft_'))
    pid = a.pid or (ft_pids.most_common(1)[0][0] if ft_pids else pids.most_common(1)[0][0])
    mine = [e for e in events if e['pid'] == pid]
    mine.sort(key=lambda e: e['ts'])

    c = Counter(e['event'] for e in mine)
    order = {'ft_ioctl': 0, 'ft_openat': 1, 'ft_open': 2, 'ft_mmap': 3, 'ft_write': 4,
             'ft_syscall': 5}
    # all render pids (exec may re-fork; include any comm containing render)
    render_pids = sorted({e['pid'] for e in events if 'render' in e['comm'].lower()} | {pid})
    render_events = [e for e in events if e['pid'] in render_pids]
    render_events.sort(key=lambda e: e['ts'])

    lines = []
    lines.append(f'== ftrace forensic report ==')
    lines.append(f'inputs: {trace_paths}')
    lines.append(f'events parsed: {len(events)}; tracked pid={pid}; render pids={render_pids}')
    lines.append(f'event counts (tracked pid): {dict(c)}')
    lines.append('')
    lines.append(f'== last {a.last_n} events of tracked pid (chronological) ==')
    for e in mine[-a.last_n:]:
        lines.append('  ' + fmt_event(e))
    lines.append('')
    # per-syscall-family summary of ioctl requests
    ioc = Counter()
    for e in mine:
        if e['event'] == 'ft_ioctl':
            f = dict(FIELD_RE.findall(e['rest']))
            v = parse_val(f.get('req', '0'))
            if v is not None:
                ioc[v] += 1
    if ioc:
        lines.append('== ioctl request histogram (tracked pid) ==')
        for v, n in ioc.most_common(30):
            lines.append(f'  0x{v:08x} x{n}  {decode_ioctl(v)}')
        lines.append('')
    # kmsg
    all_kmsg, hits = kmsg_report(kmsg_paths)
    lines.append(f'== kmsg-tail ({len(all_kmsg)} lines, {len(hits)} keyword hits) ==')
    for ln in (hits[-60:] if hits else all_kmsg[-40:]):
        lines.append('  ' + ln[:240])
    lines.append('')
    # panic hypothesis mapping (task-20 candidates)
    hyp = []
    last_io = None
    for e in reversed(mine):
        if e['event'] == 'ft_ioctl':
            f = dict(FIELD_RE.findall(e['rest']))
            last_io = parse_val(f.get('req', '0'))
            break
    if last_io is not None:
        if last_io in H7_PRIVATE:
            hyp.append('C1: last ioctl is a Maleoon/Huawei private request -> hvgr/Maleoon path (do NOT fake /dev/hvgr0)')
        if (last_io >> 8) & 0xff == 0x64:
            hyp.append('C3/C4: last ioctl is DRM -> our DBY VDI / libdrm / msm_drm path')
        if (last_io >> 8) & 0xff == 0x46 or last_io in (0x4600, 0x4601, 0x4611):
            hyp.append('C2: last ioctl is fbdev(/dev/graphics/fb0) -> Kirin VDI vs DBY fb0 mixing')
        if (last_io >> 8) & 0xff == 0x62:
            hyp.append('C5: last ioctl is binder -> IPC path')
    if any(e['event'].startswith('ft_egl') for e in mine[-80:]):
        hyp.append('EGL sequence reached: see last ft_egl_* entries (vendor-vs-mesa decision point)')
    ev_exit = [e for e in mine if e['event'] in ('sched_process_exit', 'signal_generate')]
    if ev_exit:
        hyp.append('render exit/signal events present (process killed) -> compare with panic evidence')
    if not hits and not ev_exit:
        hyp.append('C8: no kernel Oops/signal evidence captured in this window -> widen window / kmsg dumper')
    lines.append('== panic hypothesis mapping (task-20 candidates) ==')
    for h in hyp or ['(no decisive mapping; inspect last events above)']:
        lines.append('  ' + h)
    report = '\n'.join(lines) + '\n'
    print(report)
    outdir = a.out or d
    os.makedirs(outdir, exist_ok=True)
    with open(os.path.join(outdir, 'ftrace-summary.txt'), 'w') as f:
        f.write(report)
    with open(os.path.join(outdir, 'ftrace-summary.json'), 'w') as f:
        json.dump({'tracked_pid': pid, 'render_pids': render_pids,
                   'event_counts': dict(c), 'last_ioctl': last_io,
                   'hypotheses': hyp, 'last_events':
                   [fmt_event(e) for e in mine[-min(a.last_n, 500):]]}, f, indent=1)
    return 0


if __name__ == '__main__':
    raise SystemExit(main())

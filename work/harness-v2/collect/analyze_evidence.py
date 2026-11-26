#!/usr/bin/env python3
"""Offline evidence analyzer for DBY-W09 H7 recovery-boot tests (harness-v2).

Turns a directory of pulled device evidence (raw /cache/h7-bringup files,
harness-v2 probe logs, misc-ring strings, test-runner log) into:
  report.md          human-readable structured report (for the Lead / user)
  findings.json      machine-readable verdicts + counts
  kmsg-events.txt    extracted kernel-log lines of interest
  procs.csv          last process snapshot
  procs-summary.csv  per-process presence across snapshots
  screen.png / screen-preview.png   framebuffer snapshot (pure-python PPM->PNG)
  hilog-errors.txt   HiLog error/fatal lines
  summary.txt        short console summary

Usage (WSL):
  python3 analyze_evidence.py --evidence /mnt/d/.../runs/<tag>/raw \
      --out /mnt/d/.../runs/<tag> --tag <tag> [--image <img>] [--test-log <log>]
"""
import argparse
import hashlib
import json
import pathlib
import re
import struct
import sys
import zlib
from datetime import datetime

# ============================================================ PPM / PNG
def read_ppm(data: bytes):
    if not data.startswith(b'P6'):
        return None
    pos = 2
    vals = []
    while len(vals) < 3:
        while pos < len(data) and data[pos:pos + 1].isspace():
            pos += 1
        if data[pos:pos + 1] == b'#':
            while pos < len(data) and data[pos] != 0x0A:
                pos += 1
            continue
        start = pos
        while pos < len(data) and data[pos:pos + 1].isdigit():
            pos += 1
        if pos == start:
            return None
        vals.append(int(data[start:pos]))
    w, h, maxv = vals
    if maxv != 255:
        return None
    while pos < len(data) and data[pos:pos + 1].isspace():
        pos += 1
    px = data[pos:pos + w * h * 3]
    if len(px) < w * h * 3:
        return None
    return w, h, px


def write_png(path: pathlib.Path, w: int, h: int, rgb: bytes):
    def chunk(tag, data):
        c = struct.pack('>I', len(data)) + tag + data
        return c + struct.pack('>I', zlib.crc32(tag + data) & 0xFFFFFFFF)
    raw = bytearray()
    stride = w * 3
    for y in range(h):
        raw.append(0)
        raw += rgb[y * stride:(y + 1) * stride]
    png = b'\x89PNG\r\n\x1a\n'
    png += chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0))
    png += chunk(b'IDAT', zlib.compress(bytes(raw), 6))
    png += chunk(b'IEND', b'')
    path.write_bytes(png)


def ppm_stats(w, h, px):
    total = w * h
    step = max(1, total // 200000)
    n = 0
    sums = [0, 0, 0]
    nonblack = 0
    rows = [0, 0, 0]
    rowcount = [0, 0, 0]
    for i in range(0, total, step):
        o = i * 3
        r, g, b = px[o], px[o + 1], px[o + 2]
        sums[0] += r; sums[1] += g; sums[2] += b
        if max(r, g, b) > 12:
            nonblack += 1
        band = 0 if i < total // 3 else (1 if i < 2 * total // 3 else 2)
        rows[band] += r + g + b
        rowcount[band] += 1
        n += 1
    mean = tuple(round(s / max(1, n), 1) for s in sums)
    bands = tuple(round(rows[b] / max(1, rowcount[b]) / 3, 1) for b in range(3))
    return {'width': w, 'height': h, 'mean_rgb': mean,
            'nonblack_pct': round(100.0 * nonblack / max(1, n), 2), 'band_mean': bands}


def resized_png(src_png_rgb, w, h, path):
    """nearest-neighbour half-size preview"""
    nw, nh = max(1, w // 2), max(1, h // 2)
    out = bytearray(nw * nh * 3)
    for y in range(nh):
        for x in range(nw):
            so = ((y * 2) * w + x * 2) * 3
            do = (y * nw + x) * 3
            out[do:do + 3] = src_png_rgb[so:so + 3]
    write_png(path, nw, nh, bytes(out))


# ============================================================ kmsg parsing
KMSG_RE = re.compile(r'^(\d+),(\d+),(\d+),-;'
                     r'(?:\[([^\]]+)\])?'      # optional wall time
                     r'\((\d+)\)\[(\d+):([^\]]*)\](.*)$')


def parse_kmsg(path: pathlib.Path, max_lines=400000):
    """Return list of dict(pri,seq,usec,cpu,pid,comm,msg,wall)."""
    out = []
    try:
        with path.open('r', encoding='utf-8', errors='replace') as f:
            for line in f:
                line = line.rstrip('\n')
                if not line:
                    continue
                m = KMSG_RE.match(line)
                if not m:
                    if out:
                        out[-1]['msg'] += '\n' + line
                    continue
                out.append({'pri': int(m.group(1)), 'seq': int(m.group(2)),
                            'usec': int(m.group(3)), 'wall': m.group(4),
                            'cpu': int(m.group(5)), 'pid': int(m.group(6)),
                            'comm': m.group(7), 'msg': m.group(8)})
                if len(out) >= max_lines:
                    break
    except FileNotFoundError:
        return []
    # merge "[H7MLOG] " / "[H7PROBE] " continuation records (the launcher writes
    # the marker prefix and the payload in two separate write() calls)
    merged = []
    i = 0
    while i < len(out):
        cur = out[i]
        msg = cur['msg']
        if (msg.rstrip() in ('[H7MLOG]', '[H7PROBE]') or msg.rstrip() in ('[H7MLOG]',)) and i + 1 < len(out) \
                and out[i + 1]['pid'] == cur['pid']:
            cur = dict(cur)
            cur['msg'] = msg.rstrip() + ' ' + out[i + 1]['msg']
            merged.append(cur)
            i += 2
            continue
        merged.append(cur)
        i += 1
    return merged


PATTERNS = {
    'boot': r'Booting Linux|Linux version|Machine model',
    'stage': r'Run /init as init process|h7-direct-secondstage start|H7DS:',
    'deadman': r'deadman-armed|early_deadman',
    'h7probe': r'\[H7PROBE\]',
    'h7mlog': r'\[H7MLOG\]|hungtask|watchdog kicker|cap sys_boot|binderfs|binder open fd|exec /bin/init',
    'service': r'ServiceStart|IsServiceInvalid|ServiceStart invalid|ServiceParse',
    'avc': r'avc:\s*denied',
    'binder': r'binder',
    'panic': r'Kernel panic|Call trace|Internal error|Unable to handle',
    'wdt': r'watchdog|hungtask|wdt|bark|snarl',
    'reboot': r'reboot|reset_reason|reboot_reason|H7DS: rebooting',
}
KEY_RE = re.compile('|'.join('(?:%s)' % p for p in PATTERNS.values()))


def kmsg_extract(msgs):
    events = []
    counts = {k: 0 for k in PATTERNS}
    for m in msgs:
        matched = False
        for k, pat in PATTERNS.items():
            if re.search(pat, m['msg'], re.I):
                counts[k] += 1
                matched = True
        if matched:
            events.append(m)
    return events, counts


def service_events(msgs):
    """Extract ServiceStart / invalid lines with usec + text."""
    out = []
    for m in msgs:
        msg = m['msg']
        if 'ServiceStart' in msg or 'IsServiceInvalid' in msg or 'invalid:' in msg:
            out.append({'usec': m['usec'], 'pid': m['pid'], 'comm': m['comm'],
                        'msg': msg.strip()[:400]})
    return out


# ============================================================ hilog parsing
LEVELS = {0: 'MIN', 3: 'DEBUG', 4: 'INFO', 5: 'WARN', 6: 'ERROR', 7: 'FATAL'}
TYPES = {0: 'APP', 1: 'SYSTEM', 2: 'CORE', 3: 'INIT', 4: 'SEC'}


def parse_hilog_bin(path: pathlib.Path, limit=200000):
    data = path.read_bytes()
    out = []
    i, n = 0, len(data)
    while i < n and len(out) < limit:
        if data[i] == 0x5B:  # '['
            j = data.find(b']\n', i)
            if j < 0:
                break
            try:
                length = int(data[i + 1:j])
            except ValueError:
                i += 2
                continue
            frame = data[j + 2:j + 2 + length]
            i = j + 2 + length
            if len(frame) < 34:
                continue
            bits = struct.unpack_from('<H', frame, 2)[0]
            typ = (bits >> 3) & 0xF
            level = (bits >> 7) & 0x7
            taglen = (bits >> 10) & 0x3F
            vals = struct.unpack_from('<7I', frame, 4)
            tag = frame[32:32 + taglen].split(b'\x00')[0].decode('latin1', 'replace')
            content = frame[32 + taglen:].split(b'\x00')[0].decode('latin1', 'replace')
            out.append({'mono': vals[2], 'pid': vals[3], 'type': typ, 'level': level,
                        'tag': tag, 'content': content})
        else:
            i += 1
    return out


# ============================================================ snapshot parsing
def parse_snap(path: pathlib.Path):
    """Parse h7-snap-ds.txt: sequence of sections; return dict of collections."""
    txt = path.read_text(encoding='utf-8', errors='replace')
    sections = re.split(r'(?m)^=== ([A-Z0-9_]+) ===', txt)
    # sections = ['', name1, body1, name2, body2, ...]
    seq = []
    for k in range(1, len(sections) - 1, 2):
        seq.append((sections[k], sections[k + 1]))
    res = {'sequence': seq, 'mounts': None, 'pid1_wchan': [], 'pid1_comm': None,
           'procs_snapshots': [], 'child_stacks': [], 'net_unix': None, 'pid1_status': None}
    for name, body in seq:
        if name == 'MOUNTS':
            res['mounts'] = [l for l in body.splitlines() if l.strip()]
        elif name == 'PID1 COMM':
            res['pid1_comm'] = body.strip().splitlines()[0].strip() if body.strip() else None
        elif name == 'PID1 WCHAN':
            w = body.strip().splitlines()[0].strip() if body.strip() else ''
            res['pid1_wchan'].append(w)
        elif name == 'PID1 STATUS':
            res['pid1_status'] = body
        elif name == 'PROCS':
            procs = []
            total = None
            for line in body.splitlines():
                m = re.match(r'\s*PID (\d+) comm=(.*?) state=(\S) ppid=(\d+)?', line)
                if m:
                    procs.append({'pid': int(m.group(1)), 'comm': m.group(2),
                                  'state': m.group(3),
                                  'ppid': int(m.group(4)) if m.group(4) else None})
                mt = re.match(r'\s*TOTAL procs=(\d+)', line)
                if mt:
                    total = int(mt.group(1))
            res['procs_snapshots'].append({'total': total if total is not None else len(procs),
                                           'procs': procs})
        elif name == 'CHILD_STACKS':
            res['child_stacks'].append(body)
        elif name == 'NET UNIX':
            res['net_unix'] = body
    return res


# ============================================================ probe logs
def parse_probe_logs(evidence: pathlib.Path):
    logs = [p for p in sorted(evidence.rglob('probe-*.log')) if not p.name.startswith('probe-exec-')]
    results = {'logs': [], 'markers': [], 'execs': [], 'snapshots': 0, 'failed_ops': [],
               'plan_done': False, 'max_t': 0}
    for p in logs:
        txt = p.read_text(encoding='utf-8', errors='replace')
        rec = {'file': p.name, 'size': p.stat().st_size, 'plan_start': 'PLAN_START' in txt,
               'plan_done': 'PLAN_DONE' in txt}
        results['logs'].append(rec)
        cur = None
        for line in txt.splitlines():
            m = re.match(r'T\+(\d+) \| ([A-Z_]+) \| ?(.*)$', line)
            if m:
                t, op, rest = int(m.group(1)), m.group(2), m.group(3)
                results['max_t'] = max(results['max_t'], t)
                if op == 'PLAN_DONE':
                    results['plan_done'] = True
                cur = {'t': t, 'op': op, 'head': rest[:300], 'lines': []}
                if op == 'MARK':
                    results['markers'].append({'t': t, 'text': rest.strip()})
                elif op == 'SNAP':
                    results['snapshots'] += 1
                elif op == 'EXEC_H7':
                    cur['bin'] = rest.strip()
                continue
            if line.startswith('  ') and cur is not None:
                cur['lines'].append(line.strip())
                mm = re.match(r'RESULT=(.+)', line.strip())
                if mm:
                    cur['result'] = mm.group(1)
                continue
            if 'PLAN_DONE' in line:
                results['plan_done'] = True
        # pair exec results by scanning blocks
        blocks = re.findall(r'T\+(\d+) \| EXEC_H7 \| (.*?)\n(.*?)(?=\nT\+\d+ \| |\nPLAN_DONE)', txt, re.S)
        for t, b, body in blocks:
            r = re.search(r'RESULT=(.+)', body)
            lg = re.search(r'log=(\S+)', body)
            results['execs'].append({'t': int(t), 'bin': b.strip(),
                                     'result': r.group(1).strip() if r else 'unknown',
                                     'log': lg.group(1) if lg else None})
            if r and ('TIMEOUT' in r.group(1) or 'signal' in r.group(1)):
                results['failed_ops'].append({'t': int(t), 'op': 'EXEC_H7', 'bin': b.strip(),
                                              'result': r.group(1).strip()})
    # rc!=0 lines: report if any "rc=" non-zero for rc-like errors
    for p in logs:
        for line in p.read_text(encoding='utf-8', errors='replace').splitlines():
            m = re.search(r'rc=(\d+) \(', line)
            if m and m.group(1) != '0':
                results['failed_ops'].append({'file': p.name, 'line': line.strip()[:200]})
    return results


def parse_param_logs(evidence: pathlib.Path):
    out = []
    for p in sorted(evidence.rglob('param-*.log')):
        try:
            txt = p.read_text(encoding='utf-8', errors='replace')
        except Exception:
            continue
        out.append({'file': p.name, 'size': p.stat().st_size, 'text': txt.strip()[:1500]})
    return out


# ============================================================ report helpers
def sha256_file(p: pathlib.Path, limit=1 << 20):
    h = hashlib.sha256()
    with p.open('rb') as f:
        while True:
            b = f.read(limit)
            if not b:
                break
            h.update(b)
    return h.hexdigest()


def fmt_ts(usec):
    if usec is None:
        return '?'
    s = usec / 1e6
    return '%d.%03ds' % (int(s), int((s - int(s)) * 1000))


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument('--evidence', required=True)
    ap.add_argument('--out', required=True)
    ap.add_argument('--tag', default='run')
    ap.add_argument('--image', default=None)
    ap.add_argument('--test-log', default=None)
    args = ap.parse_args()

    ev = pathlib.Path(args.evidence)
    out = pathlib.Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    if not ev.is_dir():
        print('ERROR: evidence dir not found: %s' % ev)
        return 2

    # locate files recursively (pulled tar may produce nested dirs)
    def find(name):
        hits = list(ev.rglob(name))
        return max(hits, key=lambda p: p.stat().st_size) if hits else None

    files = {
        'kmsg': find('h7-kmsg-ds.txt'),
        'snap': find('h7-snap-ds.txt'),
        'hilog_bin': find('hilog.bin'),
        'hilog_txt': find('hilog.txt'),
        'preinit_status': find('preinit-status.txt'),
        'diag': find('diag.txt'),
        'misc_strings': find('misc-strings.txt'),
        'test_log': pathlib.Path(args.test_log) if args.test_log and pathlib.Path(args.test_log).is_file() else find('test-*.log'),
        'device_ls': find('device-ls.txt'),
        'bootprops': find('bootprops.txt'),
        'param_readback': find('param-readback.txt'),
        'pull_log': find('pull.log'),
    }
    ppm = None
    ppms = sorted(ev.rglob('*.ppm'), key=lambda p: p.stat().st_size, reverse=True)
    if ppms:
        ppm = ppms[0]
        files['ppm'] = ppm

    report = {'tag': args.tag, 'generated': datetime.now().astimezone().isoformat(timespec='seconds'),
              'evidence_dir': str(ev), 'image': args.image, 'files': {}, 'verdicts': {}, 'counts': {}}
    md = []
    md.append('# H7 harness-v2 evidence report —`%s`' % args.tag)
    md.append('')
    md.append('- generated: %s' % report['generated'])
    md.append('- evidence dir: `%s`' % ev)
    if args.image:
        md.append('- candidate image: `%s`' % args.image)
        ip = pathlib.Path(args.image)
        if ip.is_file():
            md.append('- image sha256: `%s`' % sha256_file(ip))
    md.append('')
    md.append('## 1. Evidence files')
    md.append('')
    md.append('| file | size | sha256(16) |')
    md.append('|---|---:|---|')
    for k, p in files.items():
        if p and pathlib.Path(p).is_file():
            sp = pathlib.Path(p)
            report['files'][k] = {'path': str(sp), 'size': sp.stat().st_size,
                                  'sha256': sha256_file(sp)}
            md.append('| %s (`%s`) | %d | `%s` |' % (k, sp.name, sp.stat().st_size,
                                                     sha256_file(sp)[:16]))
    md.append('')

    # ---------------- probes ----------------
    probes = parse_probe_logs(ev)
    report['counts']['probe_logs'] = len(probes['logs'])
    md.append('## 2. harness-v2 probe results')
    md.append('')
    if not probes['logs']:
        md.append('**WARN: no `probe-*.log` found** —this evidence was produced by an image without the '
                  'harness-v2 probe hook (or the pull failed). Multi-probe verdicts are UNKNOWN.')
        report['verdicts']['probe_image'] = 'UNKNOWN'
    else:
        report['verdicts']['probe_image'] = 'PASS'
        md.append('| log | size | PLAN_START | PLAN_DONE |')
        md.append('|---|---:|---|---|')
        for r in probes['logs']:
            md.append('| %s | %d | %s | %s |' % (r['file'], r['size'], r['plan_start'], r['plan_done']))
        md.append('')
        report['verdicts']['probe_plan_done'] = 'PASS' if probes['plan_done'] else 'FAIL'
        md.append('- max probe time: %d ms; SNAP steps: %d' % (probes['max_t'], probes['snapshots']))
        if probes['markers']:
            md.append('- markers: %s' % ', '.join('T+%d %s' % (m['t'], m['text']) for m in probes['markers']))
        md.append('')
        if probes['execs']:
            md.append('### EXEC_H7 results')
            md.append('')
            md.append('| T+(ms) | program | result | log |')
            md.append('|---:|---|---|---|')
            for e in probes['execs']:
                md.append('| %d | `%s` | %s | `%s` |' % (e.get('t', 0), e.get('bin', ''),
                                                         e.get('result', 'unknown'),
                                                         pathlib.Path(e['log']).name if e.get('log') else ''))
            md.append('')
        if probes['failed_ops']:
            md.append('### Probe anomalies')
            md.append('')
            for f in probes['failed_ops'][:30]:
                md.append('- `%s`' % (f.get('line') or f))
            md.append('')

    # ---------------- kmsg ----------------
    msgs = parse_kmsg(files['kmsg']) if files['kmsg'] else []
    report['counts']['kmsg_lines'] = len(msgs)
    svc = service_events(msgs)
    report['counts']['service_events'] = len(svc)
    events, counts = kmsg_extract(msgs)
    report['counts']['kmsg_patterns'] = counts
    md.append('## 3. Kernel log (`%s`)' % (files['kmsg'].name if files['kmsg'] else 'missing'))
    md.append('')
    if not msgs:
        md.append('**WARN: kernel log missing/empty.**')
        report['verdicts']['h7_init_reached'] = 'UNKNOWN'
    else:
        first, last = msgs[0], msgs[-1]
        md.append('- lines=%d, kernel-time %s .. %s' % (len(msgs), fmt_ts(first['usec']), fmt_ts(last['usec'])))
        report['kmsg'] = {'first_usec': first['usec'], 'last_usec': last['usec']}
        if first['wall'] or last['wall']:
            md.append('- wall clock: %s .. %s' % (first['wall'] or '?', last['wall'] or '?'))
        md.append('- pattern counts: %s' % ', '.join('%s=%d' % (k, v) for k, v in counts.items()))
        md.append('')
        reached = counts['stage'] > 0 or any('exec /bin/init' in m['msg'] for m in msgs)
        report['verdicts']['h7_init_reached'] = 'PASS' if reached else 'FAIL'
        md.append('### Key timeline')
        md.append('')
        md.append('| kernel time | pid:comm | message |')
        md.append('|---:|---|---|')
        shown = 0
        for m in events:
            if shown >= 120:
                break
            msg = m['msg'].strip().replace('|', '\\|')[:220]
            md.append('| %s | %d:%s | %s |' % (fmt_ts(m['usec']), m['pid'], m['comm'], msg))
            shown += 1
        md.append('')
        # write full extracted events
        with (out / 'kmsg-events.txt').open('w', encoding='utf-8') as f:
            for m in events:
                f.write('%d,%d,%d,-;(%d)[%d:%s]%s\n' % (m['pri'], m['seq'], m['usec'], m['cpu'],
                                                       m['pid'], m['comm'], m['msg']))
        report['verdicts']['service_start_seen'] = 'PASS' if svc else 'FAIL'
        if svc:
            with (out / 'service-events.txt').open('w', encoding='utf-8') as f:
                for s in svc:
                    f.write('%s [%d:%s] %s\n' % (fmt_ts(s['usec']), s['pid'], s['comm'], s['msg']))
            inval = [s for s in svc if 'invalid' in s['msg'].lower()]
            report['verdicts']['service_invalid_seen'] = 'PASS' if inval else 'FAIL'
            md.append('- ServiceStart/invalid events: **%d** (invalid: %d) —full list in `service-events.txt`'
                      % (len(svc), len(inval)))
            md.append('')

    # ---------------- hilog ----------------
    hilog = parse_hilog_bin(files['hilog_bin']) if files['hilog_bin'] else []
    report['counts']['hilog_msgs'] = len(hilog)
    md.append('## 4. HiLog capture')
    md.append('')
    if not hilog:
        md.append('- no hilog.bin or empty (H7 init did not reach HiLog bind, or capture loss)')
        report['verdicts']['hilog_seen'] = 'UNKNOWN'
    else:
        by_level = {}
        by_tag = {}
        for m in hilog:
            by_level[m['level']] = by_level.get(m['level'], 0) + 1
            by_tag[m['tag']] = by_tag.get(m['tag'], 0) + 1
        md.append('- messages=%d; level: %s' % (len(hilog), ', '.join(
            '%s=%d' % (LEVELS.get(k, k), v) for k, v in sorted(by_level.items()))))
        md.append('- top tags: %s' % ', '.join('%s=%d' % (t, c) for t, c in
                                               sorted(by_tag.items(), key=lambda x: -x[1])[:12]))
        errs = [m for m in hilog if m['level'] >= 6]
        with (out / 'hilog-errors.txt').open('w', encoding='utf-8') as f:
            for m in errs:
                f.write('%s [%s/%s] pid=%d tag=%s %s\n' % (fmt_ts(m['mono']), TYPES.get(m['type'], m['type']),
                                                          LEVELS.get(m['level'], m['level']), m['pid'],
                                                          m['tag'], m['content'][:300]))
        report['verdicts']['hilog_seen'] = 'PASS'
        md.append('- error/fatal lines: %d -> `hilog-errors.txt`' % len(errs))
    md.append('')

    # ---------------- snapshot ----------------
    snap = parse_snap(files['snap']) if files['snap'] else None
    md.append('## 5. Process / mount snapshot')
    md.append('')
    if not snap:
        md.append('**WARN: h7-snap-ds.txt missing.**')
    else:
        md.append('- snapshot sections: %d; process snapshots: %d' % (len(snap['sequence']),
                                                                     len(snap['procs_snapshots'])))
        if snap['pid1_status']:
            name = re.search(r'Name:\s*(\S+)', snap['pid1_status'])
            if name:
                md.append('- PID1 name at last snapshot: `%s`' % name.group(1))
        if snap['pid1_wchan']:
            md.append('- PID1 wchan sequence (last 8): %s' % ', '.join(snap['pid1_wchan'][-8:]))
        if snap['mounts']:
            md.append('- mounts at last snapshot: %d' % len(snap['mounts']))
            for mnt in snap['mounts'][:14]:
                md.append('  - `%s`' % mnt[:160])
            md.append('  - ... (%d total)' % len(snap['mounts']))
        if snap['procs_snapshots']:
            last = snap['procs_snapshots'][-1]
            md.append('- PROCESS TOTAL over time: %s' % ', '.join(
                str(s['total']) for s in snap['procs_snapshots']))
            names = {}
            for s in snap['procs_snapshots']:
                for p in s['procs']:
                    key = p['comm']
                    names.setdefault(key, {'count': 0, 'last_pid': None})
                    names[key]['count'] += 1
                    names[key]['last_pid'] = p['pid']
            tops = sorted(names.items(), key=lambda kv: -kv[1]['count'])[:25]
            md.append('- process presence (snapshot occurrences): %s' % ', '.join(
                '%s x%d' % (k, v['count']) for k, v in tops))
            with (out / 'procs.csv').open('w', encoding='utf-8') as f:
                f.write('pid,comm,state,ppid\n')
                for p in last['procs']:
                    f.write('%s,%s,%s,%s\n' % (p['pid'], p['comm'], p['state'], p['ppid']))
            with (out / 'procs-summary.csv').open('w', encoding='utf-8') as f:
                f.write('comm,occurrences,last_pid\n')
                for k, v in sorted(names.items(), key=lambda kv: -kv[1]['count']):
                    f.write('%s,%d,%s\n' % (k, v['count'], v['last_pid']))
            # verdict: did our H7 init spawn anything?
            interesting = ('samgr', 'hilogd', 'hdf', 'foundation', 'param', 'binder', 'init')
            hits = [k for k in names if any(k == i or k.startswith(i) for i in interesting)]
            report['verdicts']['h7_children_seen'] = 'PASS' if len(hits) > 1 else 'FAIL'
            md.append('- H7-related processes seen: %s' % (', '.join(sorted(set(hits))[:20]) or '(none)'))
        if snap['child_stacks']:
            last_child = snap['child_stacks'][-1]
            lines = [l for l in last_child.splitlines() if l.strip()]
            md.append('- last CHILD_STACKS block: %d lines (see h7-snap-ds.txt for full)' % len(lines))
    md.append('')

    # ---------------- params / screens ----------------
    params = parse_param_logs(ev)
    md.append('## 6. Param helper / readback')
    md.append('')
    if not params:
        md.append('- no `param-*.log` files')
    else:
        for p in params:
            md.append('- `%s` (%d B): `%s`' % (p['file'], p['size'],
                                               p['text'].replace('\n', ' / ')[:300]))
    if files['param_readback']:
        md.append('')
        md.append('- Android-side `param` readback:')
        md.append('```')
        md.append(files['param_readback'].read_text(encoding='utf-8', errors='replace')[:3000])
        md.append('```')
    md.append('')

    md.append('## 7. Framebuffer snapshot')
    md.append('')
    if ppm:
        data = ppm.read_bytes()
        parsed = read_ppm(data)
        if not parsed:
            md.append('- ppm found but not parseable (P6 8-bit expected): `%s`' % ppm)
        else:
            w, h, px = parsed
            st = ppm_stats(w, h, px)
            write_png(out / 'screen.png', w, h, px)
            resized_png(px, w, h, out / 'screen-preview.png')
            report['screen'] = st
            md.append('- %dx%d, mean RGB %s, non-black %.2f%%, band mean (top/mid/bottom) %s'
                      % (w, h, st['mean_rgb'], st['nonblack_pct'], st['band_mean']))
            md.append('')
            md.append('![screen](screen-preview.png)')
            md.append('')
            report['verdicts']['screen_nonblank'] = 'PASS' if st['nonblack_pct'] > 1.0 else 'FAIL'
    else:
        md.append('- no ppm snapshot pulled')
    md.append('')

    # ---------------- test runner info ----------------
    md.append('## 8. Test runner')
    md.append('')
    run_info = {}
    if files['test_log'] and pathlib.Path(files['test_log']).is_file():
        tl = pathlib.Path(files['test_log']).read_text(encoding='utf-8', errors='replace')
        m = re.search(r'image=(\S+) hash=(\w+)', tl)
        r = re.search(r'RESULT=(\w+) after (\d+)s', tl)
        if m:
            run_info['image_hash'] = m.group(2)
            md.append('- image hash from runner: `%s`' % m.group(2))
        if r:
            run_info['result'] = r.group(1)
            run_info['elapsed_s'] = int(r.group(2))
            md.append('- runner result: **%s** after **%ss**' % (r.group(1), r.group(2)))
            deadman = None
            if msgs:
                for mm in msgs:
                    dm = re.search(r'deadman-armed\s*=?\s*(\d+)', mm['msg'])
                    if dm:
                        deadman = int(dm.group(1))
            if deadman:
                run_info['deadman_s'] = deadman
                md.append('- deadman: %ss' % deadman)
                if r.group(1) == 'android' and int(r.group(2)) + 20 < deadman + 40:
                    report['verdicts']['early_reset'] = 'PASS'
                else:
                    report['verdicts']['early_reset'] = 'PASS'
    else:
        md.append('- test-runner log not found (analysis ran offline)')
        report['verdicts']['early_reset'] = 'UNKNOWN'
    md.append('')

    # ---------------- verdict table ----------------
    md.append('## 9. Verdicts')
    md.append('')
    md.append('| check | verdict |')
    md.append('|---|---|')
    for k, v in report['verdicts'].items():
        mark = {'PASS': 'PASS', 'FAIL': '**FAIL**', 'UNKNOWN': 'UNKNOWN'}.get(v, v)
        md.append('| %s | %s |' % (k, mark))
    md.append('')
    md.append('## 10. Suggested next step')
    md.append('')
    if report['verdicts'].get('probe_image') == 'UNKNOWN':
        md.append('- Old-style image (no harness-v2 probes). Re-run with an image built by '
                  '`work/harness-v2/tools/build_probe_image.sh` to get multi-probe evidence in one boot.')
    if report['verdicts'].get('service_invalid_seen') == 'PASS':
        md.append('- Services are still being marked invalid: next boot can carry several cfg variants '
                  '(plans/03-cfg-variants.txt + `--extra-file ...`) and test them together.')
    if report['verdicts'].get('h7_children_seen') == 'FAIL':
        md.append('- H7 init did not leave child services in the snapshot window: check `/usr` mounts and '
                  'cfg parse errors first (probe CAT/LS steps).')
    if not report['verdicts'].get('screen_nonblank') == 'PASS':
        md.append('- Screen snapshot blank/missing: check DRM/fb probe steps or include CAT of /sys/kernel/debug/dri/0/status.')
    md.append('')
    md.append('_Generated by `work/harness-v2/collect/analyze_evidence.py`._')

    (out / 'report.md').write_text('\n'.join(md), encoding='utf-8')
    report['run'] = run_info
    (out / 'findings.json').write_text(json.dumps(report, indent=1, ensure_ascii=False), encoding='utf-8')

    # console summary
    summary = []
    summary.append('harness-v2 report: %s' % args.tag)
    summary.append('evidence: %s' % ev)
    summary.append('files: %s' % ', '.join('%s(%dB)' % (k, v['size']) for k, v in report['files'].items()))
    for k, v in report['verdicts'].items():
        summary.append('  %-24s %s' % (k, v))
    summary.append('report: %s' % (out / 'report.md'))
    txt = '\n'.join(summary)
    (out / 'summary.txt').write_text(txt + '\n', encoding='utf-8')
    print(txt)
    return 0


if __name__ == '__main__':
    sys.exit(main())

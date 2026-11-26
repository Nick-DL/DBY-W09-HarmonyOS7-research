#!/usr/bin/env python3
"""Validate a harness-v2 probe plan file.

Usage: validate_plan.py <plan.txt> [--deadman 150] [--json]
Exit 0 = ok; 1 = errors; 2 = file missing.

Checks:
  * tag= optional, sanitized
  * every step line matches "<ms>|<OP>|..." and has a known OP
  * step times are non-decreasing (the runner executes them in file order)
  * last step time + 3000 ms < deadman_seconds (unless --allow-overrun)
Prints a summary used by build_probe_image.sh and by the analyzer report.
"""
import argparse
import json
import pathlib
import re
import sys

KNOWN_OPS = {
    'MARK': 1,          # MARK|text
    'SNAP': 1,          # SNAP|label
    'STAT': 1,          # STAT|path
    'CAT': 2,           # CAT|path|maxbytes(optional)
    'LS': 1,            # LS|dir
    'MOUNTS': 0,        # MOUNTS
    'OPENRW': 1,        # OPENRW|path
    'READPROC': 2,      # READPROC|pid|file(optional)
    'COPY': 2,          # COPY|src-in-image|dst
    'EXEC_H7': 2,       # EXEC_H7|timeout_s|bin[|arg...]
}


def parse(path: pathlib.Path):
    res = {'file': str(path), 'tag': None, 'deadman_hint': None, 'steps': [], 'errors': [],
           'warnings': []}
    cur = 0
    for lineno, raw in enumerate(path.read_text(encoding='utf-8', errors='replace').splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith('#'):
            continue
        if not line[0].isdigit():
            if '=' in line:
                k, _, v = line.partition('=')
                k = k.strip()
                if k == 'tag':
                    t = re.sub(r'[^A-Za-z0-9_-]', '_', v.strip())[:60]
                    if t:
                        res['tag'] = t
                    else:
                        res['errors'].append('line %d: empty tag' % lineno)
                elif k == 'deadman_hint':
                    try:
                        res['deadman_hint'] = int(v.strip())
                    except ValueError:
                        res['errors'].append('line %d: bad deadman_hint' % lineno)
            else:
                res['errors'].append('line %d: not a step and not key=value: %r' % (lineno, line))
            continue
        parts = line.split('|')
        try:
            at = int(parts[0])
        except ValueError:
            res['errors'].append('line %d: bad time field' % lineno)
            continue
        op = parts[1].strip() if len(parts) > 1 else ''
        if op not in KNOWN_OPS:
            res['errors'].append('line %d: unknown op %r (known: %s)'
                                 % (lineno, op, ','.join(sorted(KNOWN_OPS))))
            continue
        minargs = KNOWN_OPS[op]
        extra = len(parts) - 2
        if extra < minargs:
            res['errors'].append('line %d: %s needs >=%d arg(s), got %d'
                                 % (lineno, op, minargs, extra))
            continue
        if at < cur:
            res['errors'].append('line %d: time %d ms is before previous step %d ms'
                                 % (lineno, at, cur))
        cur = at
        res['steps'].append({'at_ms': at, 'op': op, 'args': parts[2:], 'line': lineno})
    if not res['tag']:
        res['tag'] = 'probe'
        res['warnings'].append('no tag= line; defaulting to tag=probe')
    res['max_ms'] = res['steps'][-1]['at_ms'] if res['steps'] else 0
    res['op_counts'] = {}
    for s in res['steps']:
        res['op_counts'][s['op']] = res['op_counts'].get(s['op'], 0) + 1
    return res


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument('plan')
    ap.add_argument('--deadman', type=int, default=None)
    ap.add_argument('--allow-overrun', action='store_true')
    ap.add_argument('--json', action='store_true')
    args = ap.parse_args()
    p = pathlib.Path(args.plan)
    if not p.is_file():
        print('ERROR: plan not found: %s' % p)
        return 2
    r = parse(p)
    if args.deadman is not None and r['max_ms'] + 3000 >= args.deadman * 1000 and not args.allow_overrun:
        r['errors'].append(
            'plan overruns deadman: last step %d ms + 3000 ms >= deadman %d ms; '
            'raise --deadman, shorten plan, or pass --allow-overrun'
            % (r['max_ms'], args.deadman * 1000))
    if args.json:
        print(json.dumps(r, indent=1, ensure_ascii=False))
    else:
        print('plan: %s' % p)
        print('  tag=%s deadman_hint=%s steps=%d max_time=%d ms ops=%s'
              % (r['tag'], r['deadman_hint'], len(r['steps']), r['max_ms'],
                 ', '.join('%s:%d' % (k, v) for k, v in sorted(r['op_counts'].items()))))
        for w in r['warnings']:
            print('  WARN: %s' % w)
        for e in r['errors']:
            print('  ERROR: %s' % e)
    return 1 if r['errors'] else 0


if __name__ == '__main__':
    sys.exit(main())

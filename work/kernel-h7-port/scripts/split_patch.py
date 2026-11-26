#!/usr/bin/env python3
"""Split a multi-file unified diff (no diff --git, '--- a/x' style) into one
patch per file, so rejects from 4.19.157 adaptation stay attributable."""
from pathlib import Path
import sys

def flush(block, outdir):
    if not block:
        return None
    name = None
    for l in block:
        if l.startswith('+++ '):
            name = l[6:].strip()
            break
    if not name or name == '/dev/null':
        return None
    name = name.replace('/', '__')
    (outdir / (name + '.patch')).write_text(''.join(block))
    return name

def main(src_patch, outdir):
    lines = Path(src_patch).read_text().splitlines(True)
    outdir = Path(outdir)
    outdir.mkdir(parents=True, exist_ok=True)
    blocks = []
    cur = []
    for ln in lines:
        is_start = ln.startswith('--- ') and (ln.startswith('--- /dev/null') or ln.startswith('--- a/'))
        if is_start and cur:
            blocks.append(cur)
            cur = []
        if is_start or cur:
            cur.append(ln)
        elif ln.strip():
            raise SystemExit('unexpected leading content: ' + ln)
    if cur:
        blocks.append(cur)
    names = [flush(b, outdir) for b in blocks]
    names = [n for n in names if n]
    print(f'split {len(names)} file patches into {outdir}')
    for n in names:
        print(' ', n)

if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])

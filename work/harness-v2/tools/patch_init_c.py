#!/usr/bin/env python3
"""Patch an h7_preinit_vNN.c launcher source into a harness-v2 probe image source.

Two minimal, generic edits (nothing else is touched):
  1. deadman:   early_deadman(<old>)        -> early_deadman(<new>)
                mlog("deadman-armed", <old>) -> mlog("deadman-armed", <new>)
  2. probe hook: fork+exec /h7probe /probe-plan.txt right before the final
     "chroot and exec the H7 second-stage init as PID1" block.

The patched file is written to the harness-v2 build dir; the reference source
tree under work/boot-image is read-only for this tool.

Usage:
  python3 patch_init_c.py --base <h7_preinit_vNN.c> --out <patched.c> \
      [--deadman 150] [--probe /h7probe] [--plan /probe-plan.txt]
Exit 0 on success; prints a unified-diff summary line per applied patch.
"""
import argparse
import hashlib
import pathlib
import re
import sys

ANCHOR = '/* chroot and exec the H7 second-stage init as PID1 */'
ANCHOR_FALLBACK = '/* static binaries (H7 init) ignore LD_PRELOAD'

HOOK = '''    /* ===== harness-v2: spawn the timed multi-probe runner =================
     * Runs as a child of PID1 in the pre-chroot root, so it can reach
     * /mnt/cache/h7-bringup and the mounted /usr tree while PID1 execs the
     * H7 second-stage init. Output: /mnt/cache/h7-bringup/probe-<tag>.log
     * ===================================================================== */
    {
        i64 pr_pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pr_pid == 0) {
            char *pr_av[3];
            pr_av[0] = (char *)"%(probe)s";
            pr_av[1] = (char *)"%(plan)s";
            pr_av[2] = 0;
            char *pr_env[2];
            pr_env[0] = (char *)"PATH=/";
            pr_env[1] = 0;
            sys3(SYS_execve, (i64)pr_av[0], (i64)pr_av, (i64)pr_env);
            sys1(SYS_exit, 0);
        }
        mlog("h7probe pid", pr_pid);
    }
'''


def patch_deadman(text: str, new_deadman: int):
    hits = []

    def repl(m):
        hits.append(m.group(0))
        return 'early_deadman(%d)' % new_deadman
    text2, n1 = re.subn(r'early_deadman\(\s*\d+\s*\)', repl, text, count=1)
    text2, n2 = re.subn(r'mlog\("deadman-armed",\s*\d+\)',
                        'mlog("deadman-armed", %d)' % new_deadman, text2, count=1)
    return text2, n1, n2


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument('--base', required=True, help='reference h7_preinit_vNN.c (read-only)')
    ap.add_argument('--out', required=True, help='patched source to write')
    ap.add_argument('--deadman', type=int, default=None,
                    help='new deadman seconds (default: keep base value)')
    ap.add_argument('--probe', default='/h7probe')
    ap.add_argument('--plan', default='/probe-plan.txt')
    args = ap.parse_args()

    base = pathlib.Path(args.base)
    src = base.read_text(encoding='utf-8', errors='replace')
    out = src
    patches = []

    if 'HARNESS_V2_PROBE_HOOK' in src:
        print('ERROR: base already contains a harness-v2 hook; pass an unpatched source', file=sys.stderr)
        return 2

    if args.deadman is not None:
        out, n1, n2 = patch_deadman(out, args.deadman)
        if n1 == 0:
            print('WARN: early_deadman(...) call not found; deadman unchanged', file=sys.stderr)
        else:
            patches.append('deadman=%d (early_deadman,%d mlog,%d)' % (args.deadman, n1, n2))

    hook = HOOK % {'probe': args.probe, 'plan': args.plan}
    # mark the hook so double-patching is detected on the generated file
    hook = hook.replace('/* ===== harness-v2: spawn', '/* HARNESS_V2_PROBE_HOOK: ===== harness-v2: spawn', 1)
    if ANCHOR in out:
        out = out.replace(ANCHOR, hook + ANCHOR, 1)
        patches.append('probe hook before "%s"' % ANCHOR)
    elif ANCHOR_FALLBACK in out:
        out = out.replace(ANCHOR_FALLBACK, hook + ANCHOR_FALLBACK, 1)
        patches.append('probe hook before fallback anchor')
    else:
        print('ERROR: could not find an injection anchor in %s' % base, file=sys.stderr)
        print('       expected: %s' % ANCHOR, file=sys.stderr)
        return 3

    outp = pathlib.Path(args.out)
    outp.parent.mkdir(parents=True, exist_ok=True)
    outp.write_text(out, encoding='utf-8')

    print('patched: %s' % base.name)
    print('  -> %s (%d bytes, sha256 %s)' % (outp, len(out),
          hashlib.sha256(out.encode()).hexdigest()[:16]))
    for p in patches:
        print('  * %s' % p)
    return 0


if __name__ == '__main__':
    sys.exit(main())

#!/usr/bin/env python3
"""Inject the B0 side-car runner spawn hook into a copy of an h7_preinit source.

Does NOT modify work/boot-image (read-only input). The patched source is written
to --out (under work/b0-runner/build/... by default) and can be:
  * compiled directly (tools/build_b0_image.sh does this), or
  * passed to work/harness-v2/tools/build_probe_image.sh --base <patched.c>
    (the harness tool then adds its own /h7probe hook on top; both hooks are
    independent and its anchor is preserved).

Hook semantics (running in the pre-chroot PID1 context, right before the final
"chroot and exec the H7 second-stage init as PID1" block):
  - fork a child that execs /b0runner from the initramfs root;
  - /b0runner itself waits for the H7 init param service, chroots to /usr and
    starts the configured services (default: samgr; --all adds ueventd);
  - optional tuning file /b0-runner.args in the initramfs root is honoured by
    the runner itself (space separated options, e.g. "--all --duration 150").

Usage:
  python3 work/b0-runner/integration/patch_b0_runner.py \
      --base work/boot-image/h7/h7_preinit_v64.c \
      --out  work/b0-runner/build/preinit_b0/h7_preinit_v64_b0.c \
      [--runner-path /b0runner] [--diff-out <path>]
Exit 0 on success; nonzero on anchor/idempotency problems.
"""
import argparse
import difflib
import hashlib
import pathlib
import sys

ANCHOR = '/* chroot and exec the H7 second-stage init as PID1 */'
ANCHOR_FALLBACK = '/* static binaries (H7 init) ignore LD_PRELOAD'
MARKER = 'B0RUNNER_HOOK'

HOOK = '''    /* ===== %(marker)s: spawn the B0 side-car service runner ================
     * Runs as a child of PID1 in the pre-chroot root. It waits for the H7 init
     * param service (/usr/dev/unix/socket/paramservice), chroots to /usr and
     * fork/execs the services listed in its built-in table (default: samgr;
     * --all adds ueventd). This bypasses the broken init ServiceStart path.
     * Optional tuning: /b0-runner.args in the initramfs root.
     * Evidence: /mnt/cache/h7-bringup/b0-runner.log, b0-<svc>.log, b0-status.txt
     * ====================================================================== */
    {
        i64 b0_pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (b0_pid == 0) {
            char *b0_av[2];
            b0_av[0] = (char *)"%(runner)s";
            b0_av[1] = 0;
            char *b0_env[3];
            b0_env[0] = (char *)"PATH=/";
            b0_env[1] = (char *)"HOME=/";
            b0_env[2] = 0;
            sys3(SYS_execve, (i64)b0_av[0], (i64)b0_av, (i64)b0_env);
            sys1(SYS_exit, 0);
        }
        mlog("b0runner pid", b0_pid);
    }
'''


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", required=True, help="reference h7_preinit_vNN.c (read-only)")
    ap.add_argument("--out", required=True, help="patched source to write")
    ap.add_argument("--runner-path", default="/b0runner",
                    help="path of the runner binary inside the initramfs (default /b0runner)")
    ap.add_argument("--strip-probe", action="store_true",
                    help="remove the base's temporary 'direct samgr probe' blocks "
                         "(h7_preinit_v70+) so the B0 runner is the only samgr launcher")
    ap.add_argument("--diff-out", default=None, help="optional unified diff output path")
    args = ap.parse_args()

    base = pathlib.Path(args.base)
    if not base.is_file():
        print("ERROR: base not found: %s" % base, file=sys.stderr)
        return 2
    src = base.read_text(encoding="utf-8", errors="replace")
    orig = src
    if MARKER in src:
        print("ERROR: base already contains a %s hook; pass an unpatched source" % MARKER,
              file=sys.stderr)
        return 2

    stripped = ""
    if args.strip_probe:
        # h7_preinit_v70+ contains two temporary blocks used for the ds78 M1
        # direct-exec experiment:  "/* direct samgr probe: ... */"  and the
        # sampler that follows it, both located just before "/* logger child */".
        # B0 must be the only samgr launcher in one boot, so drop them.
        start_marker = "    /* direct samgr probe:"
        end_marker = "    /* logger child */"
        s = src.find(start_marker)
        e = src.find(end_marker, s + 1) if s >= 0 else -1
        if s >= 0 and e > s:
            # back up to the beginning of the start marker's line
            line_start = src.rfind("\n", 0, s) + 1
            stripped = src[line_start:e]
            src = src[:line_start] + src[e:]
            print("stripped: %d bytes / %d lines of direct samgr probe blocks"
                  % (len(stripped), stripped.count("\n")))
        else:
            print("WARN: --strip-probe given but the direct-probe markers were not "
                  "found in %s (base may not contain them)" % base.name, file=sys.stderr)

    hook = HOOK % {"marker": MARKER, "runner": args.runner_path}
    if ANCHOR in src:
        pos = src.find(ANCHOR)
        line_start = src.rfind("\n", 0, pos) + 1
        prefix = src[line_start:pos]  # indentation of the anchor line
        out = src[:line_start] + hook + prefix + src[pos:]
        where = ANCHOR
    elif ANCHOR_FALLBACK in src:
        pos = src.find(ANCHOR_FALLBACK)
        line_start = src.rfind("\n", 0, pos) + 1
        prefix = src[line_start:pos]
        out = src[:line_start] + hook + prefix + src[pos:]
        where = ANCHOR_FALLBACK
    else:
        print("ERROR: no injection anchor found in %s" % base, file=sys.stderr)
        print("       expected one of: %r / %r" % (ANCHOR, ANCHOR_FALLBACK), file=sys.stderr)
        return 3

    outp = pathlib.Path(args.out)
    outp.parent.mkdir(parents=True, exist_ok=True)
    outp.write_text(out, encoding="utf-8")

    print("patched: %s" % base.name)
    print("  anchor : %s" % where)
    print("  -> %s (%d bytes, sha256 %s)"
          % (outp, len(out), hashlib.sha256(out.encode()).hexdigest()[:16]))
    print("  runner : %s" % args.runner_path)

    if args.diff_out:
        diff = difflib.unified_diff(
            orig.splitlines(keepends=True),
            out.splitlines(keepends=True),
            fromfile="a/" + base.name,
            tofile="b/" + base.name,
            n=3,
        )
        p = pathlib.Path(args.diff_out)
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text("".join(diff), encoding="utf-8")
        print("  diff   : %s" % p)
    return 0


if __name__ == "__main__":
    sys.exit(main())

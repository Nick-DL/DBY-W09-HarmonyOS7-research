#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Apply the O2 OOBE integration to a copy of work/boot-image/h7/fb_screen.h.

Two insertions (the whole integration is deliberately tiny):
  1) #include "oobe_ui.h"  right before the "main child" section, i.e. after
     fb_drm_commit2 / fb_dump_ppm / fb_scan_procs / fb_render_frame are defined;
  2) in fb_screen_child(), before the existing `for (;;)` log loop:
         if (use_drm && open_rd("/no-oobe") < 0) {
             fb_oobe_run(&drm, &s);   /* never returns: splash + 4-page OOBE */
         }
     The original log loop is kept as the fallback (and is reachable by adding
     an empty /no-oobe file to the initramfs).

Usage:
  python3 patch_fb_screen.py --base <fb_screen.h> --out <patched fb_screen.h> \
      [--diff-out integration/fb_screen_oobe.patch]
"""
import argparse
import difflib
import pathlib
import sys

INCLUDE_ANCHOR = "/* ---------------- main child ---------------- */"
INCLUDE_BLOCK = (
    "/* ---- G4 OOBE UI (task-23): 4-page interactive first-boot UI ----\n"
    " *  self-contained renderer: DRM pages, touch input, auto demo.\n"
    " *  Disable at runtime by putting an empty /no-oobe file in the initramfs. */\n"
    '#include "oobe_ui.h"\n\n'
    "/* ---------------- main child ---------------- */"
)

PS_ANCHOR = (
    "    struct fb_ps ps;\n"
    "    for (i64 k = 0; k < (i64)sizeof(ps); k++) ((char *)&ps)[k] = 0;\n"
)
CALL_BLOCK = PS_ANCHOR + (
    "\n"
    "    /* G4 OOBE UI: after the DRM display is up, hand the panel to the OOBE\n"
    "     * renderer (splash -> welcome/language/network/done, touch or auto demo).\n"
    "     * The log loop below stays as the fallback (also for /no-oobe builds). */\n"
    "    if (use_drm && open_rd(\"/no-oobe\") < 0) {\n"
    "        fb_oobe_run(&drm, &s);   /* never returns while the panel is alive */\n"
    "    }\n"
)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--diff-out", default=None)
    args = ap.parse_args()

    base = pathlib.Path(args.base)
    src = base.read_text(encoding="utf-8", errors="replace")
    orig = src

    if 'oobe_ui.h' in src:
        print("ERROR: base already contains the OOBE include", file=sys.stderr)
        return 2
    if INCLUDE_ANCHOR not in src:
        print("ERROR: main-child anchor not found", file=sys.stderr)
        return 3
    if PS_ANCHOR not in src:
        print("ERROR: fb_ps init anchor not found", file=sys.stderr)
        return 4

    src = src.replace(INCLUDE_ANCHOR, INCLUDE_BLOCK, 1)
    src = src.replace(PS_ANCHOR, CALL_BLOCK, 1)

    out = pathlib.Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(src, encoding="utf-8")

    print("patched: %s" % out)
    print("  + #include \"oobe_ui.h\" (before main child)")
    print("  + fb_oobe_run() call in fb_screen_child (before log loop)")

    if args.diff_out:
        diff = difflib.unified_diff(
            orig.splitlines(keepends=True),
            src.splitlines(keepends=True),
            fromfile="a/work/boot-image/h7/fb_screen.h",
            tofile="b/work/boot-image/h7/fb_screen.h",
            n=4,
        )
        d = pathlib.Path(args.diff_out)
        d.parent.mkdir(parents=True, exist_ok=True)
        d.write_text("".join(diff), encoding="utf-8")
        print("diff    : %s" % d)
    return 0


if __name__ == "__main__":
    sys.exit(main())

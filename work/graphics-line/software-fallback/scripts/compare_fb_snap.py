#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Compare the pulled preinit framebuffer snapshot (/cache/h7-bringup/fb-snap.ppm)
with the expected self-drawn splash preview.

preinit's fb_dump_ppm() writes a P6 image downsampled by 2 in both directions
(so 1600x2560 framebuffer -> 800x1280 PPM). The expected image here is the
splash preview downsampled the same way, so a correct render is pixel-exact.

Usage:
  python3 scripts/compare_fb_snap.py <fb-snap.ppm> [--expected PNG] [--out-dir DIR]

Exit 0 = PASS (exact match), 1 = mismatch (details + diff png written), 2 = bad input.
"""
import argparse
import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_EXPECTED = os.path.join(ROOT, "assets", "splash-h7-rle-preview-1600x2560.png")


def read_ppm(path):
    raw = open(path, "rb").read()
    if raw[:2] != b"P6":
        raise SystemExit("not a P6 PPM: %s" % path)
    # tolerate comments in the header (not produced by fb_dump_ppm, but cheap)
    idx = 2
    fields = []
    while len(fields) < 3:
        while idx < len(raw) and raw[idx:idx + 1].isspace():
            idx += 1
        if raw[idx:idx + 1] == b"#":
            while idx < len(raw) and raw[idx] != 10:
                idx += 1
            continue
        start = idx
        while idx < len(raw) and not raw[idx:idx + 1].isspace():
            idx += 1
        fields.append(int(raw[start:idx]))
    idx += 1  # single whitespace after maxval
    w, h, maxv = fields
    if maxv != 255:
        raise SystemExit("unsupported maxval %d" % maxv)
    pix = raw[idx:]
    if len(pix) < w * h * 3:
        raise SystemExit("short payload: %d < %d" % (len(pix), w * h * 3))
    return w, h, pix[: w * h * 3]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("snap")
    ap.add_argument("--expected", default=DEFAULT_EXPECTED)
    ap.add_argument("--out-dir", default=None)
    args = ap.parse_args()

    w, h, pix = read_ppm(args.snap)
    exp_full = Image.open(args.expected).convert("RGB")
    # sample exactly like preinit's fb_dump_ppm (step=2: source pixels 0,2,4...);
    # PIL NEAREST resize may pick the odd sample, so slice explicitly.
    if exp_full.size != (w, h):
        ew, eh = exp_full.size
        if w != (ew + 1) // 2 or h != (eh + 1) // 2:
            raise SystemExit("expected %r is not a /2 downsample of %r" % ((w, h), (ew, eh)))
        src = exp_full.tobytes()
        out = bytearray()
        for y in range(0, eh, 2):
            row = src[y * ew * 3:(y + 1) * ew * 3]
            for x in range(0, ew, 2):
                out += row[3 * x:3 * x + 3]
        exp = Image.frombytes("RGB", (w, h), bytes(out))
    else:
        exp = exp_full
    ref = exp.tobytes()

    out_dir = args.out_dir or os.path.join(ROOT, "data")
    os.makedirs(out_dir, exist_ok=True)
    got = Image.frombytes("RGB", (w, h), pix)
    got.save(os.path.join(out_dir, "fb-snap-actual.png"))
    exp.save(os.path.join(out_dir, "fb-snap-expected.png"))

    diff = sum(1 for a, b in zip(pix, ref) if a != b)
    total = len(pix)
    print("snapshot : %s (%dx%d, %d bytes)" % (args.snap, w, h, total))
    print("expected : %s" % args.expected)
    if diff == 0:
        print("RESULT: PASS - snapshot is pixel-identical to the expected splash frame")
        return 0

    # failure: quantify + produce a red-highlight diff image
    s = 0
    bad = Image.new("RGB", (w, h))
    bp = bad.load()
    n_bad = 0
    for i in range(0, total, 3):
        a = ref[i:i + 3]
        b = pix[i:i + 3]
        d = abs(a[0] - b[0]) + abs(a[1] - b[1]) + abs(a[2] - b[2])
        s += d
        if d != 0:
            n_bad += 1
        x = (i // 3) % w
        y = (i // 3) // w
        bp[x, y] = (255, 0, 0) if d > 24 else (max(a[0], b[0]), max(a[1], b[1]), max(a[2], b[2]))
    bad.save(os.path.join(out_dir, "fb-snap-diff.png"))
    print("RESULT: FAIL - differing bytes %d/%d (%.2f%%), differing pixels %d, mean-abs %.3f" % (
        diff, total, 100.0 * diff / total, n_bad, s / float(max(1, total // 3))))
    print("wrote %s/fb-snap-{actual,expected,diff}.png" % out_dir)
    return 1


if __name__ == "__main__":
    sys.exit(main())

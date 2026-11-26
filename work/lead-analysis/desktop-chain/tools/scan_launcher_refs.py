#!/usr/bin/env python3
"""Scan donor system for launcher/bootevent producers and key service cfgs.

Read-only. Emits a text report under work/lead-analysis/desktop-chain/raw/.
"""
import os
import re

OUT = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/desktop-chain/raw"
SYS = "/var/tmp/w10sys/system"
NEEDLES = [
    "bootevent.boot.completed",
    "bootevent.launcher.ready",
    "bootevent.wms.ready",
    "bootevent.appfwk.ready",
    "bootevent.lockscreen.ready",
    "bootevent.renderservice.ready",
    "bootevent.samgr.ready",
    "bootevent.appspawn.started",
    "bootevent.bootanimation.finished",
    "com.ohos.sceneboard",
    "SceneBoard",
]
TEXT_EXT = {".cfg", ".json", ".xml", ".txt", ".cfg.bak", ".para", ".conf", ".rc"}
BIN_DIRS = ["bin", "lib64", "lib64/chipset-sdk", "lib64/chipset-sdk-sp", "lib64/platformsdk", "lib64/module"]


def scan_text_tree(root, out):
    for dirpath, _dirnames, filenames in os.walk(root):
        for fn in filenames:
            if not fn.lower().endswith(tuple(TEXT_EXT)):
                continue
            p = os.path.join(dirpath, fn)
            try:
                data = open(p, "rb").read()
            except OSError:
                continue
            for n in NEEDLES:
                if n.encode() in data:
                    out.append((p, n, "text"))


def scan_bins(root, out, max_size=200 * 1024 * 1024):
    for dirpath, _dirnames, filenames in os.walk(root):
        for fn in filenames:
            p = os.path.join(dirpath, fn)
            try:
                if os.path.getsize(p) > max_size:
                    continue
                data = open(p, "rb").read()
            except OSError:
                continue
            for n in NEEDLES:
                if n.encode() in data:
                    out.append((p, n, "binary"))


def main():
    os.makedirs(OUT, exist_ok=True)
    out = []
    scan_text_tree(os.path.join(SYS, "etc"), out)
    scan_text_tree(os.path.join(SYS, "profile"), out)
    for d in BIN_DIRS:
        p = os.path.join(SYS, d)
        if os.path.isdir(p):
            scan_bins(p, out)
    # also scan whole system bin/lib64 shallow? already covered
    report = os.path.join(OUT, "launcher-bootevent-refs.txt")
    with open(report, "w", encoding="utf-8") as f:
        for p, n, kind in out:
            f.write(f"{n}\t{kind}\t{p}\n")
    print("refs:", len(out), "->", report)
    from collections import Counter
    c = Counter((n, p) for p, n, k in out)
    for (n, p), cnt in sorted(c.items()):
        print(f"{n:35s} {p}")


if __name__ == "__main__":
    main()

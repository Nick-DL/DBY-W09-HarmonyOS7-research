#!/usr/bin/env python3
"""Find launcher start/bootevent firing logic in donor system (read-only)."""
import os
import re

SYS = "/var/tmp/w10sys/system"
TREES = ["/var/tmp/w10sys/system", "/var/tmp/w10mnt-vendor", "/var/tmp/w10mnt-chip_prod",
         "/var/tmp/w10mnt-sys_prod"]
NEEDLES = [b"launcher.ready", b"wms.ready", b"appfwk.ready", b"lockscreen.ready",
           b"main.bundles.ready", b"priv_app.bootevents", b"sceneboard.MainAbility",
           b"com.ohos.sceneboard.MainAbility", b"defaultLauncher", b"StartLauncher",
           b"preload", b"Preload"]

hits = []


def scan(path, kind):
    try:
        if os.path.getsize(path) > 300 * 1024 * 1024:
            return
        data = open(path, "rb").read()
    except OSError:
        return
    for n in NEEDLES:
        if n in data:
            hits.append((n.decode(), kind, path))


for tree in TREES:
    for dirpath, dirnames, filenames in os.walk(tree):
        for fn in filenames:
            p = os.path.join(dirpath, fn)
            scan(p, "file")

# HAP bundles: scan zip members too (module.json etc. are deflate-compressed, so raw scan
# only catches stored files; still useful for .so inside HAPs usually deflated -> skip)
print("hits:", len(hits))
out = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/desktop-chain/raw/launcher-start-refs.txt"
with open(out, "w", encoding="utf-8") as f:
    for n, kind, p in sorted(hits):
        f.write(f"{n}\t{p}\n")
        print(f"{n:32s} {p}")

print("\n=== install_list.json SceneBoard entry ===")
p = os.path.join(SYS, "etc/app/install_list.json")
try:
    import json
    d = json.load(open(p, encoding="utf-8", errors="replace"))
    entries = d.get("install_list", d) if isinstance(d, dict) else d
    for e in entries if isinstance(entries, list) else []:
        if isinstance(e, dict):
            b = str(e.get("bundleName", ""))
            if "scene" in b.lower() or "launcher" in b.lower() or "systemui" in b.lower():
                print(json.dumps(e, ensure_ascii=False))
except Exception as ex:  # noqa: BLE001
    print("err:", ex)

print("\n=== priv_app.bootevents search ===")
for tree in TREES:
    for dirpath, _dirs, filenames in os.walk(tree):
        for fn in filenames:
            if "bootevent" in fn.lower() or fn == "priv_app.bootevents":
                print(os.path.join(dirpath, fn))

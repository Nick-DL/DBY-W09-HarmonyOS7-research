#!/usr/bin/env python3
import json, pathlib, collections
base = pathlib.Path("/var/tmp/w10sys/system/etc/init")
vals = collections.Counter()
examples = {}
nosandbox = []
for f in sorted(base.glob("*.cfg")):
    try:
        d = json.loads(f.read_text(errors="replace"))
    except Exception:
        continue
    for svc in d.get("services", []) or []:
        n = svc.get("name")
        if "sandbox" in svc:
            v = svc.get("sandbox")
            vals[str(v)] += 1
            examples.setdefault(str(v), []).append((n, f.name, svc.get("path")))
        else:
            nosandbox.append((n, f.name, svc.get("path")))
print("sandbox value counts:", dict(vals))
for k, v in vals.items():
    print(f"\n== sandbox={k}: {len(v)} services; examples:")
    for e in v[:5]:
        print("   ", e)
print(f"\n== services without sandbox field: {len(nosandbox)}; first 10:")
for e in nosandbox[:10]:
    print("   ", e)
# samgr/hdf_devmgr/appspawn details
for want in ("samgr", "hdf_devmgr", "appspawn", "foundation", "render_service", "window_manager", "composer_host", "allocator_host"):
    for f in base.glob("*.cfg"):
        try:
            d = json.loads(f.read_text(errors="replace"))
        except Exception:
            continue
        for svc in d.get("services", []) or []:
            if svc.get("name") == want:
                print(f"\n[{want}] file={f.name} sandbox={svc.get('sandbox')} path={svc.get('path')} uid={svc.get('uid')} start-mode={svc.get('start-mode')}")

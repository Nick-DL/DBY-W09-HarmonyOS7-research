#!/usr/bin/env python3
"""Third-stage queries: boot-phase jobs, key services, launcher refs, SA profile."""
import json
import os
import re

ROOT = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/desktop-chain"
INV = os.path.join(ROOT, "raw", "donor-init-inventory.json")
data = json.load(open(INV, encoding="utf-8"))
services, jobs = data["services"], data["jobs"]

PHASES = {"init", "pre-init", "early-fs", "post-fs", "post-fs-data", "late-fs", "early-boot",
          "boot", "post-init", "bootanimation", "services:bootanimation"}

print("====== BOOT-PHASE JOBS (service ops) ======")
for j in jobs:
    if j.get("name") in PHASES and j.get("service_ops"):
        print(f"[{j['file']}] {j['name']} cond={j.get('condition')}")
        for op in j["service_ops"]:
            print(f"    {op['kind']} {op['target']}")

print("\n====== BOOT-PHASE JOBS (param ops) ======")
for j in jobs:
    if j.get("name") in PHASES and j.get("param_ops"):
        print(f"[{j['file']}] {j['name']} cond={j.get('condition')}")
        for op in j["param_ops"]:
            print("   ", op["cmd"])

print("\n====== SERVICES start-mode boot/condition (key names) ======")
KEY = re.compile(r"(hdf|gpu|composer|allocator|mmi|input|wms|window|render|graphic|display|sensor|"
                 r"appspawn|foundation|samgr|sa_main|bootanim|param|access|hilog|ueventd|storage|account|"
                 r"bundle|ability|ams|dms|pms|installs|sceneboard|launcher)", re.I)
for s in services:
    if (s.get("start_mode") in ("boot", "condition") or s.get("bootevents")) and KEY.search(s.get("name") or ""):
        print(f"{s.get('name'):42s} file={s.get('file'):32s} mode={s.get('start_mode'):9s} "
              f"cond={s.get('condition')} ondemand={s.get('ondemand')} bootevent={s.get('bootevents')} path={s.get('path')}")

print("\n====== FOUNDATION SA PROFILE (sorted) ======")
fa = data["profiles"].get("foundation.json", {})
sas = fa.get("systemabilities", [])
def idd(x):
    try:
        return int(x.get("name"))
    except Exception:  # noqa: BLE001
        return 999999
for sa in sorted(sas, key=idd):
    print(f"id={sa.get('name')} lib={sa.get('libpath')} phase={sa.get('bootphase')} "
          f"roc={sa.get('run-on-create')} depend={sa.get('depend')}")

print("\n====== LAUNCHER / SCENEBOARD / AA REFERENCES IN CFG FILES ======")
pat = re.compile(r"(sceneboard|launcher|window_manager|wms|aa start|ability start|starta|scene)", re.I)
seen = set()
for s in services:
    blob = json.dumps(s, ensure_ascii=False)
    if pat.search(blob) and s.get("file") not in seen:
        seen.add(s.get("file"))
        print("svc:", s.get("file"), s.get("name"), "|", blob[:300])
for j in jobs:
    blob = json.dumps(j, ensure_ascii=False)
    if pat.search(blob):
        print("job:", j.get("file"), j.get("name"), "|", blob[:300])

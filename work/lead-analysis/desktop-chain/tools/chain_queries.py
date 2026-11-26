#!/usr/bin/env python3
"""Second-stage queries over donor-init-inventory.json (desktop chain)."""
import json
import os

ROOT = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/desktop-chain"
INV = os.path.join(ROOT, "raw", "donor-init-inventory.json")
OUT = os.path.join(ROOT, "raw")

data = json.load(open(INV, encoding="utf-8"))
services = data["services"]
jobs = data["jobs"]
bevents = data["bootevents"]

print("====== BOOTEVENTS (19) ======")
for k in sorted(bevents):
    v = bevents[k]
    print(k)
    for x in v["defined_by_services"]:
        print("   defined:", x)
    for x in v["used_in_jobs"]:
        print("   job:", x)

print("\n====== JOBS THAT START/STOP/RESET SERVICES ======")
for j in jobs:
    if j.get("service_ops"):
        cond = j.get("condition")
        print(f"[{j['tree'].split('/')[-3] if j['tree'].count('/')>3 else j['tree']}/{j['file']}] job={j['name']} condition={cond}")
        for op in j["service_ops"]:
            print(f"    {op['kind']} {op['target']}")

print("\n====== PARAM OPS IN JOBS (setparam/set_bootevent/unset_bootevent) ======")
for j in jobs:
    if j.get("param_ops"):
        print(f"[{j['file']}] job={j['name']} condition={j.get('condition')}")
        for op in j["param_ops"]:
            print("   ", op["cmd"])

print("\n====== SERVICES BY start-mode / condition ======")
for s in services:
    if s.get("start_mode") or s.get("condition") or s.get("ondemand") or s.get("disabled"):
        print(f"{s.get('name'):45s} file={s.get('file'):35s} start_mode={s.get('start_mode')} ondemand={s.get('ondemand')} condition={s.get('condition')} disabled={s.get('disabled')} socket={s.get('socket')}")

print("\n====== SERVICES: path/args for graphics/input/hdf/app chain ======")
want = ("render_service", "hdf_devhost", "hdf_devmgr", "hdf_peripheral", "composer_host", "allocator_host",
        "multimodalinput", "mmi", "appspawn", "foundation", "samgr", "bootanimation", "param_watcher",
        "ddgr", "access_token", "hilogd", "ueventd", "dms", "wms", "window")
for s in services:
    n = (s.get("name") or "").lower()
    if any(w in n for w in want):
        print(f"{s.get('name'):40s} file={s.get('file'):35s} path={s.get('path')} uid={s.get('uid')} bootevents={s.get('bootevents')}")

print("\n====== FOUNDATION SA PROFILE ======")
fa = data["profiles"].get("foundation.json", {})
sas = fa.get("systemabilities", [])
print("process:", fa.get("process"), "SA count:", len(sas))
for sa in sas:
    print(f"id={sa.get('name')} lib={sa.get('libpath')} phase={sa.get('bootphase')} run_on_create={sa.get('run-on-create')} depend={sa.get('depend')}")

json.dump({
    "bootevents": bevents,
    "foundation_sa": sas,
}, open(os.path.join(OUT, "chain-queries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("\nwritten:", os.path.join(OUT, "chain-queries.json"))

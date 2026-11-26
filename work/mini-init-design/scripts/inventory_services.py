#!/usr/bin/env python3
"""Offline inventory of H7 donor init configs for the mini-init feasibility study.
Run inside WSL:  python3 /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/mini-init-design/scripts/inventory_services.py
Read-only: only reads /var/tmp/w10* donor trees.
"""
import glob
import json
import os
import sys
from collections import Counter, defaultdict

ROOTS = [
    "/var/tmp/w10sys/system/etc/init",
    "/var/tmp/w10mnt-vendor/etc/init",
    "/var/tmp/w10mnt-sys_prod/etc/init",
    "/var/tmp/w10mnt-chip_prod/etc/init",
]

def load_cfgs():
    cfgs = []
    for root in ROOTS:
        for f in sorted(glob.glob(os.path.join(root, "*.cfg"))):
            try:
                with open(f, "r", errors="replace") as fh:
                    d = json.load(fh)
            except Exception as e:  # noqa: BLE001
                cfgs.append((f, None, str(e)))
                continue
            cfgs.append((f, d, None))
    # vendor/etc/init/<subdir>/*.cfg too
    for root in ROOTS:
        for f in sorted(glob.glob(os.path.join(root, "*", "*.cfg"))):
            try:
                with open(f, "r", errors="replace") as fh:
                    d = json.load(fh)
            except Exception as e:  # noqa: BLE001
                cfgs.append((f, None, str(e)))
                continue
            cfgs.append((f, d, None))
    return cfgs

def main():
    cfgs = load_cfgs()
    services = []
    jobs = []
    errors = []
    for f, d, err in cfgs:
        if d is None:
            errors.append((f, err))
            continue
        for s in d.get("services", []) or []:
            p = s.get("path") or [""]
            services.append({
                "cfg": os.path.basename(f),
                "dir": os.path.dirname(f).replace("/var/tmp/", ""),
                "name": s.get("name"),
                "start_mode": s.get("start-mode", "normal"),
                "path0": p[0] if p else "",
                "uid": s.get("uid", "?"),
                "gid": s.get("gid"),
                "caps": s.get("caps"),
                "secon": s.get("secon", ""),
                "sandbox": s.get("sandbox"),
                "disabled": s.get("disabled", 0),
                "ondemand": s.get("ondemand", False),
                "critical": s.get("critical"),
                "importance": s.get("importance"),
                "bootevents": s.get("bootevents"),
                "socket": [x.get("name") for x in (s.get("socket") or [])],
                "env": s.get("env"),
                "jobs": s.get("jobs"),
            })
        for j in d.get("jobs", []) or []:
            jobs.append({
                "cfg": os.path.basename(f),
                "dir": os.path.dirname(f).replace("/var/tmp/", ""),
                "name": j.get("name"),
                "condition": j.get("condition"),
                "cmds": j.get("cmds") or [],
            })

    print("== cfg files:", len(cfgs), " parse errors:", len(errors))
    for e in errors:
        print("   PARSE-FAIL", e)
    print("== services:", len(services))
    print("   by start-mode:", Counter(s["start_mode"] for s in services))
    print("   by uid:", Counter(s["uid"] for s in services).most_common(20))
    print()
    print("== BOOT-MODE SERVICES (started in TriggerServices(START_MODE_BOOT)) ==")
    for s in services:
        if s["start_mode"] == "boot":
            print(json.dumps(s, ensure_ascii=False))
    print()
    print("== CONDITION-MODE SERVICES ==")
    for s in services:
        if s["start_mode"] == "condition":
            print("%-28s %-22s cfg=%-30s socket=%s" % (
                s["name"], s["path0"], s["cfg"], ",".join(x for x in s["socket"] if x)))
    print()
    print("== KEY SERVICE CFG DETAIL (traced by name) ==")
    keys = ("samgr", "foundation", "hdf_devmgr", "hdf_ext_devmgr", "hdf_peripheral",
            "appspawn", "render", "window", "display", "composer", "hilogd", "ueventd",
            "launcher", "bundle", "ability", "access_token", "dms", "softbus",
            "device_manager", "distributed", "sensors", "audio", "camera")
    for s in services:
        if any(k in (s["name"] or "") for k in keys):
            print("%-30s mode=%-9s uid=%-18s path=%s" % (
                s["name"], s["start_mode"], s["uid"], s["path0"]))
            if s["bootevents"]:
                print("    bootevents:", s["bootevents"])
            if s["socket"]:
                print("    sockets:", [x for x in s["socket"] if x])
            if s["caps"]:
                print("    caps:", s["caps"])
            print("    cfg:", s["cfg"])
    print()
    print("== JOBS with condition / trigger interest ==")
    for j in jobs:
        if j["condition"]:
            print("%-60s cond=%-50s cfg=%s" % (j["name"], j["condition"], j["cfg"]))

if __name__ == "__main__":
    main()

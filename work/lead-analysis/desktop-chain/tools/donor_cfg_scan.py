#!/usr/bin/env python3
"""Offline donor H7 init-config scanner for DBY-W09 desktop-chain analysis.

Reads unpacked WKI-W10 donor trees (read-only) and emits structured inventory:
  - every init .cfg parsed (services / jobs)
  - every bootevent referenced anywhere
  - every 'start/reset/stop/setparam/set_bootevent' command grouped by job
  - foundation.json systemability list (SA ids, libs, bootphase, depend)
Outputs JSON into work/lead-analysis/desktop-chain/raw/.
No device access, no modification of donor trees.
"""
import json
import os
import re
import sys

ROOT = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/desktop-chain"
RAW = os.path.join(ROOT, "raw")
INIT_DIRS = [
    "/var/tmp/w10sys/system/etc/init",
    "/var/tmp/w10mnt-vendor/etc/init",
    "/var/tmp/w10mnt-chip_prod/etc/init",
    "/var/tmp/w10mnt-sys_prod/variant/hw_oem/WKI-W10/etc/init",
    "/var/tmp/w10mnt-sys_prod/variant/hw_oem/WKI-W10G/etc/init",
]
INIT_CFG = "/var/tmp/w10sys/system/etc/init.cfg"
PROFILE_DIR = "/var/tmp/w10sys/system/profile"

BOOTEVENT_RE = re.compile(r"bootevent\.[A-Za-z0-9_.\-]+")
START_RE = re.compile(r"^(start|stop|reset|setparam|set_bootevent|unset_bootevent)\s+(.+)$")
CMD_KIND = ("start", "stop", "reset", "setparam", "set_bootevent", "unset_bootevent")


def load_json(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return json.load(f)
    except Exception as e:  # noqa: BLE001
        return {"_parse_error": str(e)}


def scan_cfg_file(path, src_tree):
    data = load_json(path)
    services, jobs = [], []
    if "_parse_error" not in data:
        for s in data.get("services", []) or []:
            services.append({
                "name": s.get("name"),
                "file": os.path.basename(path),
                "tree": src_tree,
                "path": s.get("path"),
                "args": s.get("args"),
                "uid": s.get("uid"),
                "gid": s.get("gid"),
                "start_mode": s.get("start-mode"),
                "ondemand": s.get("ondemand"),
                "disabled": s.get("disabled"),
                "critical": s.get("critical"),
                "bootevents": s.get("bootevents"),
                "socket": [x.get("name") for x in (s.get("socket") or []) if isinstance(x, dict)],
                "condition": s.get("condition"),
                "sandbox": s.get("sandbox"),
                "once": s.get("once"),
                "importance": s.get("importance"),
                "secon": s.get("secon"),
            })
        for j in data.get("jobs", []) or []:
            cmds = j.get("cmds") or []
            started = []
            params = []
            bootevents = []
            for c in cmds:
                if not isinstance(c, str):
                    continue
                bootevents += BOOTEVENT_RE.findall(c)
                m = START_RE.match(c.strip())
                if m:
                    kind, rest = m.group(1), m.group(2)
                    if kind in ("start", "stop", "reset"):
                        started.append({"kind": kind, "target": rest})
                    else:
                        params.append({"kind": kind, "cmd": c})
            jobs.append({
                "name": j.get("name"),
                "file": os.path.basename(path),
                "tree": src_tree,
                "condition": j.get("condition"),
                "periodic": j.get("periodic"),
                "cmd_count": len(cmds),
                "service_ops": started,
                "param_ops": params,
                "bootevents": sorted(set(bootevents)),
            })
    else:
        services.append({"file": os.path.basename(path), "tree": src_tree, "_parse_error": data["_parse_error"]})
    return services, jobs


def main():
    os.makedirs(RAW, exist_ok=True)
    all_services, all_jobs, parse_errors = [], [], []
    files = []
    for d in INIT_DIRS:
        if not os.path.isdir(d):
            continue
        for name in sorted(os.listdir(d)):
            p = os.path.join(d, name)
            if not os.path.isfile(p):
                continue
            if not name.endswith(".cfg"):
                continue
            files.append(p)
            svcs, jobs = scan_cfg_file(p, d)
            all_services += svcs
            all_jobs += jobs
    if os.path.isfile(INIT_CFG):
        files.append(INIT_CFG)
        svcs, jobs = scan_cfg_file(INIT_CFG, os.path.dirname(INIT_CFG))
        all_services += svcs
        all_jobs += jobs
    for s in all_services:
        if "_parse_error" in s:
            parse_errors.append(s)

    bootevents = {}
    for s in all_services:
        be = s.get("bootevents")
        vals = []
        if isinstance(be, str):
            vals = [be]
        elif isinstance(be, list):
            vals = [str(x) for x in be]
        for v in vals:
            bootevents.setdefault(v, {"defined_by_services": [], "used_in_jobs": []})["defined_by_services"].append(
                f"{s.get('tree')}/{s.get('file')}:{s.get('name')}")
    for j in all_jobs:
        for be in j.get("bootevents", []):
            bootevents.setdefault(be, {"defined_by_services": [], "used_in_jobs": []})["used_in_jobs"].append(
                f"{j.get('tree')}/{j.get('file')}:{j.get('name')}")

    profiles = {}
    pf = os.path.join(PROFILE_DIR, "foundation.json")
    if os.path.isfile(pf):
        data = load_json(pf)
        profiles["foundation.json"] = {
            "process": data.get("process"),
            "systemabilities": data.get("systemability", []),
        }
    # samgr.json / other profile index
    profile_index = []
    if os.path.isdir(PROFILE_DIR):
        for name in sorted(os.listdir(PROFILE_DIR)):
            if name.endswith(".json"):
                profile_index.append(os.path.join(PROFILE_DIR, name))
        # count and names only to keep small
        profiles["_profile_file_names"] = [os.path.basename(x) for x in profile_index]

    out = {
        "init_files_scanned": files,
        "services": all_services,
        "jobs": all_jobs,
        "bootevents": bootevents,
        "parse_errors": parse_errors,
        "profiles": profiles,
    }
    with open(os.path.join(RAW, "donor-init-inventory.json"), "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    print(f"scanned files: {len(files)}  services: {len(all_services)}  jobs: {len(all_jobs)}  bootevents: {len(bootevents)}")
    print("parse errors:", parse_errors[:5], "..." if len(parse_errors) > 5 else "")
    print("output:", os.path.join(RAW, "donor-init-inventory.json"))
    # quick console summary of key services
    keys = ("samgr", "foundation", "render_service", "appspawn", "hdf_devhost", "hilogd", "ueventd",
            "multimodalinput", "bootanimation", "param_watcher", "access_token", "sa_main")
    for s in all_services:
        if s.get("name") in keys or (s.get("name") and any(k in s["name"] for k in keys)):
            print("SVC", s.get("name"), "|", s.get("file"), "| start_mode=", s.get("start_mode"),
                  "| ondemand=", s.get("ondemand"), "| bootevent=", s.get("bootevents"))


if __name__ == "__main__":
    sys.exit(main())

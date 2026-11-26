#!/usr/bin/env python3
"""Generate the mini-init service tables from the H7 donor init configs.

Offline only: reads /var/tmp/w10* donor trees, writes JSON into
work/mini-init-design/data/.  The generated file is the input for both
route B0 (side-car service runner) and route B1 (self-made PID1): both avoid
a full JSON parser at run time by baking a service table at build time.

Run (WSL):  python3 /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/mini-init-design/scripts/gen_service_table.py
"""
import glob
import json
import os
from collections import Counter, OrderedDict

ROOTS = [
    ("/var/tmp/w10sys/system/etc/init", "system"),
    ("/var/tmp/w10mnt-vendor/etc/init", "vendor"),
    ("/var/tmp/w10mnt-sys_prod/etc/init", "sys_prod"),
    ("/var/tmp/w10mnt-chip_prod/etc/init", "chip_prod"),
]
OUT_DIR = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/mini-init-design/data"

# Boot phases used by the minimal chain.  Order is the launch order.
PHASES = OrderedDict([
    ("P0-device", ["ueventd"]),
    ("P1-ipc", ["samgr"]),
    ("P2-hdf", ["hdf_devmgr", "hdf_ext_devmgr", "composer_host", "allocator_host"]),
    ("P3-render", ["render_service"]),
    ("P4-foundation", ["foundation"]),
    ("P5-spawn", ["appspawn"]),
    ("P6-input", ["multimodalinput"]),
    ("P7-support", ["param_watcher", "storage_manager", "device_activate_service",
                    "hiview", "accesstoken_service"]),
])
MINIMAL = [n for names in PHASES.values() for n in names]

# fields that matter for a fork/exec implementation
FIELDS = ["name", "cfg", "root", "start_mode", "path", "once", "ondemand",
          "disabled", "importance", "critical", "apl", "uid", "gid", "caps",
          "secon", "sandbox", "env", "socket", "file", "writepid",
          "bootevents", "jobs", "permission", "permission_acls",
          "kernel_permission", "period", "cgroup", "setuid"]


def load():
    services = {}
    jobs = []
    errors = []
    for root, tag in ROOTS:
        for f in sorted(glob.glob(os.path.join(root, "*.cfg")) +
                        glob.glob(os.path.join(root, "*", "*.cfg"))):
            try:
                with open(f, "r", errors="replace") as fh:
                    d = json.load(fh)
            except Exception as e:  # noqa: BLE001
                errors.append({"cfg": f, "error": str(e)})
                continue
            for s in d.get("services", []) or []:
                name = s.get("name")
                if not name:
                    continue
                src = {k.replace("-", "_"): v for k, v in s.items()}
                rec = {k: src.get(k) for k in FIELDS if k in src}
                rec["name"] = name
                rec["cfg"] = f
                rec["root"] = tag
                rec["start_mode"] = src.get("start_mode", "normal")
                services.setdefault(name, []).append(rec)
            for j in d.get("jobs", []) or []:
                jobs.append({"cfg": f, "root": tag, "name": j.get("name"),
                             "condition": j.get("condition"),
                             "cmds": j.get("cmds") or []})
    return services, jobs, errors


def main():
    services, jobs, errors = load()
    os.makedirs(OUT_DIR, exist_ok=True)

    # 1) minimal launch list with the first definition found (system wins)
    minimal = []
    for phase, names in PHASES.items():
        for n in names:
            defs = services.get(n)
            if not defs:
                minimal.append({"phase": phase, "name": n, "missing": True})
                continue
            rec = dict(defs[0])
            rec["phase"] = phase
            rec["also_defined_in"] = [d["cfg"] for d in defs[1:]]
            minimal.append(rec)

    # 2) boot-mode / condition-mode census
    census = Counter()
    boot = []
    cond = []
    for name, defs in services.items():
        rec = defs[0]
        mode = rec.get("start_mode", "normal")
        census[mode] += 1
        item = {"name": name, "cfg": os.path.basename(rec["cfg"]),
                "root": rec["root"], "path": (rec.get("path") or [""])[0],
                "uid": rec.get("uid"), "bootevents": rec.get("bootevents")}
        if mode == "boot":
            boot.append(item)
        if mode == "condition":
            cond.append(item)

    # 3) cmd census of all jobs
    cmd_census = Counter()
    for j in jobs:
        for c in j["cmds"]:
            if c.strip():
                cmd_census[c.split()[0]] += 1

    # 4) jobs that start/stop services (for the boot chain)
    start_jobs = [j for j in jobs
                  if any(c.split()[0] in ("start", "stop", "reset", "exec")
                         for c in j["cmds"] if c.strip())]
    cond_jobs = [j for j in jobs if j.get("condition")]

    out = {
        "donor_roots": dict(ROOTS),
        "cfg_count": sum(1 for _ in glob.glob(ROOTS[0][0] + "/*.cfg")),
        "service_names": len(services),
        "service_defs": sum(len(v) for v in services.values()),
        "start_mode_census": dict(census),
        "parse_errors": errors,
        "minimal_chain": minimal,
        "boot_mode_services": boot,
        "condition_mode_services": cond,
        "job_cmd_census": dict(cmd_census.most_common()),
        "start_or_exec_jobs": start_jobs,
        "condition_jobs": cond_jobs,
        "all_services": {n: v for n, v in services.items()},
    }
    path = os.path.join(OUT_DIR, "h7-service-tables.json")
    with open(path, "w") as fh:
        json.dump(out, fh, indent=1, ensure_ascii=False)
    print("wrote", path, os.path.getsize(path), "bytes")
    print("services:", len(services), "defs:", out["service_defs"],
          "cfgs:", out["cfg_count"], "parse errors:", len(errors))
    print("start-mode:", dict(census))
    print("minimal entries:", len(minimal),
          "missing:", [m["name"] for m in minimal if m.get("missing")])
    print("job cmds:", list(cmd_census.most_common(15)))
    for m in minimal:
        if m.get("missing"):
            continue
        print("%-14s %-26s uid=%-10s caps=%s sockets=%s bootevents=%s" % (
            m["phase"], m["name"], m.get("uid"),
            m.get("caps"), [s.get("name") for s in (m.get("socket") or [])],
            m.get("bootevents")))


if __name__ == "__main__":
    main()

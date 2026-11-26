#!/usr/bin/env python3
"""Print detailed specs for the minimal mini-init service chain."""
import json
p = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/mini-init-design/data/h7-service-tables.json"
d = json.load(open(p))
names = [m["name"] for m in d["minimal_chain"]]
for n in names:
    defs = d["all_services"].get(n) or []
    for rec in defs:
        print("=" * 100)
        print("service:", n, " root:", rec.get("root"), " cfg:", rec.get("cfg"))
        for k in ("start_mode", "path", "uid", "gid", "caps", "secon", "sandbox",
                  "once", "ondemand", "importance", "critical", "writepid", "file",
                  "env", "bootevents", "jobs", "apl", "cgroup", "setuid",
                  "permission", "permission_acls", "kernel_permission", "period",
                  "disabled"):
            v = rec.get(k)
            if v is not None:
                if k == "permission" and isinstance(v, list):
                    print("  %-16s %d entries" % (k, len(v)))
                else:
                    print("  %-16s %s" % (k, v))
        if rec.get("socket"):
            print("  sockets:")
            for s in rec["socket"]:
                print("   ", json.dumps(s, ensure_ascii=False))
print()
print("=" * 100)
print("BOOT-MODE SERVICES (11):")
for s in d["boot_mode_services"]:
    print("  %-28s uid=%-10s method=%s bootevents=%s" % (
        s["name"], s["uid"], s["path"], s["bootevents"]))
print()
print("CONDITION SERVICES mentioning bootevent in cfg name family (first 20):")
for s in d["condition_mode_services"][:0]:
    pass
# jobs that start minimal services or other core services
print()
print("JOBS with start/stop/exec (name / condition / cmds):")
for j in d["start_or_exec_jobs"]:
    cmds = [c for c in j["cmds"] if c.split() and c.split()[0] in
            ("start", "stop", "reset", "exec", "syncexec")]
    print("  cfg=%-38s job=%-52s cond=%s" % (
        j["cfg"].split("/")[-1], j["name"], j["condition"]))
    for c in cmds:
        print("        ", c)

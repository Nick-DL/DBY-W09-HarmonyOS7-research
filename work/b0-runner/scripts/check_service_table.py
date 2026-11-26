#!/usr/bin/env python3
"""Verify the generated M2 service table against the design source of truth.

Checks:
  1. src/service_table.h is byte-identical to a fresh generator run (no drift);
  2. every service entry has the expected path/argv/uid/gids/caps/socket/
     bootevent/run_by_default value;
  3. uid/gid values agree with mini-init-design JSON + donor passwd/group
     (independent re-resolution);
  4. shared env lines are exact and the launch order matches the design.

Writes verification/service-table-check.txt; exits nonzero on mismatch.
Run in WSL: python3 work/b0-runner/scripts/check_service_table.py
"""
import json
import os
import re
import subprocess
import sys

BASE = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09"
B0 = BASE + "/work/b0-runner"
GEN = B0 + "/scripts/gen_service_table.py"
HDR = B0 + "/src/service_table.h"
MINI_JSON = BASE + "/work/mini-init-design/data/h7-service-tables.json"
DONOR = "/var/tmp/w10sys"
OUT = B0 + "/verification/service-table-check.txt"

EXPECT_ENV = [
    "PATH=/system/bin:/bin:/vendor/bin",
    "LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64",
    "HOME=/",
]

EXPECT = {
    "ueventd": dict(path="/system/bin/ueventd", argv=["/system/bin/ueventd"],
                    uid=1004, gids=[1004], caps=[1, 27, 0, 3, 6], sock=None,
                    bootevent="", rbd=0, pre=0),
    "samgr": dict(path="/system/bin/samgr", argv=["/system/bin/samgr"],
                  uid=5555, gids=[5555, 1000, 3009, 1065], caps=[],
                  sock=None, bootevent="bootevent.samgr.ready", rbd=1, pre=1),
    "hdf_devmgr": dict(path="/system/bin/hdf_devmgr",
                       argv=["/system/bin/hdf_devmgr"], uid=3044,
                       gids=[3044, 3009, 3066, 1065], caps=[], sock=None,
                       bootevent="bootevent.hdf_devmgr.ready", rbd=1, pre=0),
    "composer_host": dict(
        path="/vendor/bin/hdf_devhost",
        argv=["/vendor/bin/hdf_devhost", "-i", "12", "-n", "composer_host",
              "-p", "-8", "-s", "2"],
        uid=3036, gids=[3036, 1003, 3070, 3071, 3072, 5004], caps=[23, 1, 2],
        sock=None, bootevent="", rbd=1, pre=0),
    "allocator_host": dict(
        path="/vendor/bin/hdf_devhost",
        argv=["/vendor/bin/hdf_devhost", "-i", "11", "-n", "allocator_host"],
        uid=3041, gids=[3041, 1003, 3070], caps=[1, 2], sock=None,
        bootevent="", rbd=1, pre=0),
    "render_service": dict(path="/system/bin/render_service",
                           argv=["/system/bin/render_service"], uid=1003,
                           gids=[1000, 5000, 1065, 3070, 3036], caps=[23],
                           sock=None, bootevent="bootevent.renderservice.ready",
                           rbd=1, pre=19),
    "foundation": dict(path="/system/bin/sa_main",
                       argv=["/system/bin/sa_main",
                             "/system/profile/foundation.json"],
                       uid=5523, gids=[1000, 6005, 6666, 1065, 2002, 7011],
                       caps=[19, 5], sock=None,
                       bootevent="bootevent.bms.main.bundles.ready", rbd=1,
                       pre=21),
    "appspawn": dict(path="/system/bin/appspawn",
                     argv=["/system/bin/appspawn", "-mode appspawn",
                           "--process-name com.ohos.appspawn.startup --start-flags daemon --type standard ",
                           "--sandbox-switch on --bundle-name com.ohos.appspawn.startup --app-operate-type operate ",
                           "--render-command command --app-launch-type singleton --app-visible true"],
                     uid=0, gids=[0], caps=[],
                     sock=("AppSpawn", 0o660, 0, 6005),
                     bootevent="bootevent.appspawn.started", rbd=1, pre=8),
}
ORDER = ["ueventd", "samgr", "hdf_devmgr", "composer_host", "allocator_host",
         "render_service", "foundation", "appspawn"]


def main():
    lines = []
    fails = []

    def ok(msg):
        lines.append("PASS " + msg)

    def bad(msg):
        lines.append("FAIL " + msg)
        fails.append(msg)

    def check(cond, msg, detail=""):
        if cond:
            ok(msg)
        else:
            bad(msg + ((" :: " + detail) if detail else ""))

    r = subprocess.run([sys.executable, GEN, "--check"], capture_output=True, text=True)
    check(r.returncode == 0, "service_table.h matches generator (idempotent)",
          (r.stdout + r.stderr).strip())
    text = open(HDR, "r").read()

    def block(name):
        m = re.search(r"static const b0_svc_t b0_%s = \{(.*?)\n\};" % name, text, re.S)
        return m.group(1) if m else ""

    def arr_ints(name):
        m = re.search(r"static const int %s\[\] = \{(.*?)\n\};" % name, text, re.S)
        return [int(x) for x in re.findall(r"-?\d+", m.group(1))] if m else []

    def arr_strs(name):
        m = re.search(r"static const char \*const %s\[\] = \{(.*?)\n\};" % name, text, re.S)
        return re.findall(r'"((?:[^"\\]|\\.)*)"', m.group(1)) if m else []

    for name in ORDER:
        e = EXPECT[name]
        blk = block(name)
        check(bool(blk), "%s: table entry present" % name)
        if not blk:
            continue
        check(arr_strs("b0_%s_argv" % name) == e["argv"],
              "%s: argv == %s" % (name, e["argv"]),
              str(arr_strs("b0_%s_argv" % name)))
        m = re.search(r"b0_%s_argv,\n\s*(\d+),\n\s*(\d+)," % name, blk)
        check(m is not None and int(m.group(1)) == e["uid"],
              "%s: uid == %d" % (name, e["uid"]), str(m.groups()) if m else "missing")
        check(m is not None and int(m.group(2)) == len(e["gids"]),
              "%s: gid_count == %d" % (name, len(e["gids"])))
        check(arr_ints("b0_%s_gids" % name) == e["gids"],
              "%s: gid list == %s" % (name, e["gids"]),
              str(arr_ints("b0_%s_gids" % name)))
        m = re.search(r"b0_common_env,\n\s*(\d+),", blk)
        check(m is not None and int(m.group(1)) == len(e["caps"]),
              "%s: cap_count == %d" % (name, len(e["caps"])))
        check(arr_ints("b0_%s_caps" % name) == e["caps"],
              "%s: caps == %s" % (name, e["caps"]),
              str(arr_ints("b0_%s_caps" % name)))
        m = re.search(r"b0_%s_caps,\n\s*(\d+)," % name, blk)
        check(m is not None and int(m.group(1)) == e["pre"],
              "%s: pre_mkdir_count == %d" % (name, e["pre"]),
              m.group(1) if m else "missing")
        # socket block: after the pre_mkdirs pointer, socket_name literal then 3 ints
        if e["sock"]:
            sname, sperm, suid, sgid = e["sock"]
            check('"%s"' % sname in blk, "%s: socket name == %s" % (name, sname))
            m = re.search(r'"%s",\n\s*(\d+),\n\s*(\d+),\n\s*(\d+),'
                          % re.escape(sname), blk)
            check(m is not None and [int(x) for x in m.groups()] == [sperm, suid, sgid],
                  "%s: socket perm/uid/gid == [%s, %d, %d]"
                  % (name, oct(sperm), suid, sgid),
                  str(m.groups()) if m else "missing")
        else:
            if e["pre"] > 0:
                m = re.search(r"b0_%s_pre,\n\s*0,\n\s*0,\n\s*0,\n\s*0,"
                              % re.escape(name), blk)
            else:
                m = re.search(r"b0_%s_caps,\n(?:\s*0,\n){6}" % re.escape(name), blk)
            check(m is not None, "%s: no socket fields (all zero)" % name)
        check(('"%s"' % e["bootevent"]) in blk if e["bootevent"] else '    "",' in blk,
              "%s: bootevent == %r" % (name, e["bootevent"]))
        nums = re.findall(r"\n\s*(-?\d+),", blk)
        check(len(nums) >= 9 and int(nums[-1]) == e["rbd"],
              "%s: run_by_default == %d" % (name, e["rbd"]),
              str(nums[-2:]) if len(nums) >= 2 else "missing")

    env = arr_strs("b0_common_env")
    check(env == EXPECT_ENV, "common env lines exact", str(env))
    order = re.findall(r"&b0_(\w+),", text)
    check(order == ORDER, "launch order == design order", str(order))

    # independent re-resolution against mini-init-design + donor passwd/group
    try:
        data = json.load(open(MINI_JSON))
        chain = {r["name"]: r for r in data["minimal_chain"] if not r.get("missing")}
        users, groups = {}, {}
        for fn, table in (("/system/etc/passwd", users), ("/system/etc/group", groups)):
            for line in open(DONOR + fn, errors="replace"):
                p = line.strip().split(":")
                if len(p) >= 3 and p[2].isdigit():
                    table[p[0]] = int(p[2])
        for name in ("samgr", "hdf_devmgr", "foundation", "render_service",
                     "composer_host", "allocator_host", "appspawn"):
            rec = chain[name]
            want_uid = users.get(rec["uid"], rec["uid"])
            want_gids = [groups.get(g, g) for g in (rec.get("gid") or [])] or [want_uid]
            check(arr_ints("b0_%s_gids" % name) == want_gids,
                  "%s: gids agree with donor group %s" % (name, want_gids),
                  str(arr_ints("b0_%s_gids" % name)))
            check(re.search(r"b0_%s_argv,\n\s*%d," % (name, want_uid), block(name))
                  is not None,
                  "%s: uid agrees with donor passwd (%s)" % (name, want_uid))
    except Exception as e:  # noqa: BLE001
        bad("cross-check against mini-init-design failed: %s" % e)

    lines.append("")
    lines.append("RESULT: %s (fails=%d)" % ("PASS" if not fails else "FAIL", len(fails)))
    txt = "\n".join(lines)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w") as fh:
        fh.write(txt + "\n")
    print(txt)
    return 0 if not fails else 1


if __name__ == "__main__":
    sys.exit(main())

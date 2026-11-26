#!/usr/bin/env python3
"""Focused donor analysis for H7 desktop chain: init.cfg job graph, boot-mode services,
key cfg dumps, lib strings for launcher/wms/render readiness."""
import json
import os
import re
import subprocess

D = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/desktop-chain"
RAW = os.path.join(D, "raw")
os.makedirs(RAW, exist_ok=True)
SYS = "/var/tmp/w10sys/system"
VENDOR = "/var/tmp/w10mnt-vendor"
CHIP = "/var/tmp/w10mnt-chip_prod"

out = []


def P(*a):
    line = " ".join(str(x) for x in a)
    out.append(line)


def load(p):
    try:
        return json.load(open(p, encoding="utf-8", errors="replace"))
    except Exception as e:  # noqa: BLE001
        return {"_err": str(e)}


# ---------- 1. init.cfg job graph ----------
P("=" * 30, "init.cfg jobs and trigger commands", "=" * 30)
ic = load(os.path.join(SYS, "etc/init.cfg"))
for j in ic.get("jobs", []):
    name = j.get("name")
    cond = j.get("condition")
    cmds = j.get("cmds") or []
    trig = [c for c in cmds if isinstance(c, str) and c.strip().startswith("trigger ")]
    starts = [c for c in cmds if isinstance(c, str) and c.strip().startswith("start ")]
    P(f"JOB {name!r} condition={cond!r} cmds={len(cmds)}")
    for t in trig:
        P("   ", t)
    for s in starts:
        P("   ", s)

# ---------- 2. all explicit trigger commands across cfg files ----------
P("")
P("=" * 30, "trigger commands across all init cfgs", "=" * 30)
for root in [os.path.join(SYS, ""), VENDOR, CHIP,
             "/var/tmp/w10mnt-sys_prod/variant/hw_oem/WKI-W10"]:
    for dirpath, _dirs, files in os.walk(root):
        if os.path.basename(dirpath) != "init":
            continue
        for fn in files:
            if not fn.endswith(".cfg"):
                continue
            p = os.path.join(dirpath, fn)
            try:
                text = open(p, encoding="utf-8", errors="replace").read()
            except OSError:
                continue
            for m in re.finditer(r'"(trigger\s+[^"]+)"', text):
                P(f"{p.replace('/var/tmp/','')}: {m.group(1)}")

# ---------- 3. services by start-mode ----------
P("")
P("=" * 30, "services with start-mode boot / condition / normal", "=" * 30)
for root in [os.path.join(SYS, ""), VENDOR, CHIP,
             "/var/tmp/w10mnt-sys_prod/variant/hw_oem/WKI-W10"]:
    for dirpath, _dirs, files in os.walk(root):
        if os.path.basename(dirpath) != "init":
            continue
        for fn in files:
            if not fn.endswith(".cfg"):
                continue
            p = os.path.join(dirpath, fn)
            d = load(p)
            for s in d.get("services", []) or []:
                mode = s.get("start-mode")
                if mode is None:
                    continue
                P(f"mode={mode:9s} name={s.get('name'):40s} file={p.replace('/var/tmp/','')} "
                  f"ondemand={s.get('ondemand')} condition={s.get('condition')} bootevents={s.get('bootevents')}")

# ---------- 4. dump key cfg files ----------
P("")
P("=" * 30, "key cfg file dumps", "=" * 30)
for p in [
    os.path.join(SYS, "etc/init/bootanimation.cfg"),
    os.path.join(SYS, "etc/init/display_engine_service.cfg"),
    os.path.join(SYS, "etc/init/param_watcher.cfg"),
    os.path.join(SYS, "etc/init/musl_init.cfg"),
    os.path.join(SYS, "etc/init/hdf_ext_devmgr.cfg"),
    os.path.join(CHIP, "etc/init/hdf_devhost.cfg"),
    os.path.join(VENDOR, "etc/init/displayengine.cfg"),
    os.path.join(VENDOR, "etc/init/lcdscreen.cfg"),
    os.path.join(VENDOR, "etc/init/touchscreen.cfg"),
    os.path.join(VENDOR, "etc/init/init.gpu.cfg"),
]:
    if os.path.isfile(p):
        P("")
        P("##### " + p.replace("/var/tmp/", ""))
        P(open(p, encoding="utf-8", errors="replace").read())

# ---------- 5. foundation service key list ----------
P("")
P("=" * 30, "foundation service (key fields)", "=" * 30)
fd = load(os.path.join(SYS, "etc/init/foundation.cfg"))
for s in fd.get("services", []) or []:
    keys = {k: s.get(k) for k in ("name", "start-mode", "ondemand", "critical", "bootevents", "uid", "once", "disabled")}
    P(json.dumps(keys, ensure_ascii=False))

# ---------- 6. strings scan selected binaries for launcher/readiness ----------
P("")
P("=" * 30, "selected binary strings (bootevent/launcher/wms/render)", "=" * 30)
TARGETS = [
    "bin/bootanimation", "bin/samgr", "bin/appspawn",
    "lib64/libwms.z.so", "lib64/libwm.z.so", "lib64/librender_service.z.so",
    "lib64/librender_service_base.z.so", "lib64/libbms.z.so", "lib64/libabilityms.z.so",
    "lib64/libappms.z.so", "lib64/libfoundation.z.so", "lib64/libscene_board_helper.z.so",
    "bin/aa", "bin/hilog", "bin/hidumper",
]
NEEDLE = re.compile(rb"(bootevent\.[A-Za-z0-9_.\-]+|com\.ohos\.sceneboard|StartSceneBoard|"
                    rb"startLauncher|Launcher|launcher|boot\.completed)")
for rel in TARGETS:
    p = os.path.join(SYS, rel)
    if not os.path.isfile(p):
        continue
    data = open(p, "rb").read()
    found = sorted(set(m.group(0).decode("latin1") for m in NEEDLE.finditer(data)))
    if found:
        P("")
        P("##### " + rel)
        for f in found[:80]:
            P("   ", f)

txt = "\n".join(out)
open(os.path.join(RAW, "focused-analysis.txt"), "w", encoding="utf-8").write(txt)
print("written", os.path.join(RAW, "focused-analysis.txt"), "lines:", len(out))

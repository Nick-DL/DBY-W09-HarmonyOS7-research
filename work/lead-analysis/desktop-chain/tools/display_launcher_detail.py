#!/usr/bin/env python3
"""Display/launcher chain detail: HDF host cfgs, bootevent strings per lib, launcher start hints."""
import json
import os
import re

D = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/desktop-chain"
RAW = os.path.join(D, "raw")
SYS = "/var/tmp/w10sys/system"
CHIP = "/var/tmp/w10mnt-chip_prod"
out = []


def P(*a):
    out.append(" ".join(str(x) for x in a))


# 1. HDF host cfg dumps
P("=" * 20, "HDF host cfg dumps", "=" * 20)
for rel in ["composer_host", "allocator_host", "lcd_host", "sensor_host", "tp_host"]:
    p = f"{CHIP}/etc/init/hdf_devhost/{rel}.cfg"
    if os.path.isfile(p):
        P("")
        P("##### " + rel + ".cfg")
        P(open(p, encoding="utf-8", errors="replace").read())
# hdf_devhost service definition search
P("")
P("##### search hdf_devhost service definitions in chip_prod cfg")
for dirpath, _d, files in os.walk(f"{CHIP}/etc/init"):
    for fn in files:
        if not fn.endswith(".cfg"):
            continue
        p = os.path.join(dirpath, fn)
        txt = open(p, encoding="utf-8", errors="replace").read()
        if "hdf_devhost" in txt and '"services"' in txt:
            P("")
            P("FILE:", p)
            P(txt[:6000])

# 2. bootevent strings per selected binary/lib
P("")
P("=" * 20, "bootevent strings per binary/lib", "=" * 20)
TARGETS = [
    "bin/samgr", "bin/appspawn", "bin/bootanimation", "bin/sa_main",
    "lib64/libabilityms.z.so", "lib64/libappms.z.so", "lib64/libbms.z.so",
    "lib64/libwms.z.so", "lib64/libwm.z.so", "lib64/librender_service.z.so",
    "lib64/librender_service_base.z.so", "lib64/libscreen_session_manager.z.so",
    "lib64/libwindow_manager.z.so", "lib64/libmmi-server.z.so", "lib64/libinputmethod_service.z.so",
]
pat = re.compile(rb"bootevent\.[A-Za-z0-9_.\-]+")
for rel in TARGETS:
    p = os.path.join(SYS, rel)
    if not os.path.isfile(p):
        continue
    data = open(p, "rb").read()
    ev = sorted(set(m.group(0).decode("latin1") for m in pat.finditer(data)))
    if ev:
        P("")
        P("##### " + rel)
        for e in ev:
            P("   ", e)

# 3. cfg commands mentioning launcher/ability/sceneboard
P("")
P("=" * 20, "cfg commands / fields mentioning launcher|ability|scene|aa ", "=" * 20)
pat2 = re.compile(r"(sceneboard|ability|launcher|scene|aa\s+start|starta)", re.I)
for base in [f"{SYS}/etc/init", f"{SYS}/etc/init.cfg", f"{CHIP}/etc/init",
             "/var/tmp/w10mnt-sys_prod/variant/hw_oem/WKI-W10/etc/init",
             "/var/tmp/w10mnt-vendor/etc/init"]:
    files = []
    if os.path.isfile(base):
        files = [base]
    else:
        for dirpath, _d, fns in os.walk(base):
            files += [os.path.join(dirpath, f) for f in fns if f.endswith(".cfg")]
    for p in files:
        try:
            txt = open(p, encoding="utf-8", errors="replace").read()
        except OSError:
            continue
        for m in re.finditer(r'"([^"]{0,200})"', txt):
            s = m.group(1)
            if pat2.search(s) and not s.startswith("ohos.permission"):
                P(f"{p.replace('/var/tmp/','')}: {s}")

# 4. specific param files
P("")
P("=" * 20, "samgr.para / bootanimation.para / bms_ext.para", "=" * 20)
for f in ["samgr.para", "bootanimation.para", "bms_ext.para"]:
    p = f"{SYS}/etc/param/{f}"
    if os.path.isfile(p):
        P("")
        P("##### " + f)
        P(open(p, encoding="utf-8", errors="replace").read())

txt = "\n".join(out)
open(os.path.join(RAW, "display-launcher-detail.txt"), "w", encoding="utf-8").write(txt)
print("written", os.path.join(RAW, "display-launcher-detail.txt"), "lines", len(out))

#!/usr/bin/env python3
"""Final extraction: SA ids for key foundation libs, aa CLI usage, SceneBoard extra strings."""
import json
import os
import re

D = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/desktop-chain"
RAW = os.path.join(D, "raw")
SYS = "/var/tmp/w10sys/system"
out = []


def P(*a):
    out.append(" ".join(str(x) for x in a))


# 1. foundation.json key SA entries
fa = json.load(open(os.path.join(SYS, "profile/foundation.json"), encoding="utf-8", errors="replace"))
P("=" * 20, "foundation.json key SAs", "=" * 20)
KEY = ("libwms", "libscreen_session", "libabilityms", "libappms", "libbms", "librender", "libwindow",
       "libuv_queue", "libscene", "libinputmethod", "libmmi", "libdisplay", "libcomposer", "liballocator",
       "libfms", "libsamgr")
for sa in fa.get("systemability", []):
    lib = str(sa.get("libpath", ""))
    if any(k in lib for k in KEY):
        P(f"id={sa.get('name')} lib={lib} phase={sa.get('bootphase')} roc={sa.get('run-on-create')} "
          f"depend={sa.get('depend')} timeout={sa.get('depend_time_out')}")

# 2. aa CLI usage strings
P("")
P("=" * 20, "aa CLI strings", "=" * 20)
data = open(os.path.join(SYS, "bin/aa"), "rb").read()
ss = [s.decode("latin1") for s in re.findall(rb"[ -~]{4,}", data)]
seen = set()
for s in ss:
    if any(k in s for k in ("start", "Start", "bundle", "ability", "usage", "Usage", "-b", "-a", "help")):
        if s not in seen and len(s) < 160:
            seen.add(s)
            P("  ", s)

# 3. SceneBoard HAP extra strings
P("")
P("=" * 20, "SceneBoard HAP key strings", "=" * 20)
hap = "/tmp/sbhap/ets/modules.abc"
if os.path.isfile(hap):
    d = open(hap, "rb").read()
    for n in [b"init.sceneboard.finish", b"bootevent.launcher.ready", b"bootevent.lockscreen.ready",
              b"bootevent.boot.completed", b"startAbility", b"MainAbility"]:
        P(f"  {n.decode()}: {'FOUND' if n in d else 'not found'}")

# 4. render_service / multimodalinput profile summaries
P("")
P("=" * 20, "render_service / multimodalinput / wms profile", "=" * 20)
for f in ["render_service.json", "multimodalinput.json", "wms.json", "screen_session_manager.json"]:
    p = os.path.join(SYS, "profile", f)
    if os.path.isfile(p):
        d = json.load(open(p, encoding="utf-8", errors="replace"))
        P(f"-- {f}: process={d.get('process')} SA count={len(d.get('systemability', []))}")
        for sa in d.get("systemability", [])[:10]:
            P(f"     id={sa.get('name')} lib={sa.get('libpath')} phase={sa.get('bootphase')} dep={sa.get('depend')}")
    else:
        P(f"-- {f}: MISS")

txt = "\n".join(out)
open(os.path.join(RAW, "sa-cli-extract.txt"), "w", encoding="utf-8").write(txt)
print("written", os.path.join(RAW, "sa-cli-extract.txt"), "lines", len(out))

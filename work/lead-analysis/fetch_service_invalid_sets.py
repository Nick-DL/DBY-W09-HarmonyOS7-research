#!/usr/bin/env python3
import urllib.request, re
base = "https://raw.giteeusercontent.com/openharmony/startup_init/raw/master/services/init/standard/"
files = ["init_service.c", "init_jobs.c", "init_cmds.c", "init_group_manager.c", "init_mount.c",
         "init_signal_handler.c", "main_early.c"]
for f in files:
    try:
        d = urllib.request.urlopen(base + f, timeout=60).read().decode("utf-8", "replace")
    except Exception as e:
        print("FAIL", f, e); continue
    open("/tmp/" + f, "w").write(d)
    print(f"\n=== {f} ({len(d)} bytes) ===")
    for i, l in enumerate(d.splitlines()):
        if "SERVICE_ATTR_INVALID" in l:
            print(f"  {i+1:5d}: {l.strip()}")

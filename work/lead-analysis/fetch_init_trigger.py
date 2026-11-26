#!/usr/bin/env python3
import urllib.request, re
urls = [
 "https://raw.giteeusercontent.com/openharmony/startup_init/raw/master/services/init/standard/init.c",
 "https://raw.giteeusercontent.com/openharmony/startup_init/raw/master/services/init/standard/init_service.c",
 "https://raw.giteeusercontent.com/openharmony/startup_init/raw/master/services/init/standard/init_control_fd_service.c",
]
for u in urls:
    try:
        d = urllib.request.urlopen(u, timeout=60).read().decode("utf-8", "replace")
    except Exception as e:
        print("FAIL", u, e); continue
    name = u.rsplit("/", 1)[-1]
    open(f"/tmp/{name}", "w").write(d)
    print(f"=== {name}: {len(d)} bytes ===")
    lines = d.splitlines()
    for i, l in enumerate(lines):
        if any(k in l for k in ["TriggerServices", "PostInitTriggers", "StartModeBoot", "START_MODE_BOOT", "StartAllServices", "ScanAllServices"]):
            print(f"  {i+1:5d}: {l.strip()}")
